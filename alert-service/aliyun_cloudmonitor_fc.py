#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
阿里云云监控 -> 函数计算(FC) 语音告警处理函数

用途：
- 在阿里云云监控告警规则中选择“函数计算 FC”动作时，直接调用本函数
- 函数收到云监控事件后，按配置选择联系人并调用外呼 API 发送语音告警

特点：
- 纯函数入口：handler(event, context)，无需 Web 框架
- 联系人、API Key 等全部通过环境变量配置（不硬编码）
- 兼容多种 event 形态：bytes/str/dict，以及 body 包裹（API 网关/HTTP 触发器）
"""

import json
import logging
import os
import time
import hashlib
import tempfile
from dataclasses import dataclass
from datetime import datetime, timezone, timedelta
from enum import IntEnum
from typing import Any, Optional

import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

try:
    # Python 3.9+
    from zoneinfo import ZoneInfo  # type: ignore
except Exception:  # pragma: no cover
    ZoneInfo = None  # type: ignore


_log_level_name = os.getenv("LOG_LEVEL", "INFO").upper()
_log_level = getattr(logging, _log_level_name, logging.INFO)
# FC runtime 可能提前初始化过 logging；这里用 force=True 确保我们的 level/format 生效（Python 3.8+）
logging.basicConfig(
    level=_log_level,
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    force=True,
)
logger = logging.getLogger(__name__)
logger.setLevel(_log_level)

# 固定使用北京时间（Asia/Shanghai），避免运行环境默认 UTC 导致时间偏差
_CN_TZ = ZoneInfo("Asia/Shanghai") if ZoneInfo else timezone(timedelta(hours=8))


class Severity(IntEnum):
    """内部统一的告警级别（数字越小越严重）"""

    CRITICAL = 1
    WARNING = 2
    INFO = 3


SEVERITY_NAMES = {
    1: "灾难",
    2: "警告",
    3: "信息",
}


@dataclass
class AlertContact:
    name: str
    mobile: str
    region: str = "cn"
    # Lark 群机器人 @ 需要的用户标识（通常是 open_id / user_id）
    lark_user_id: str = ""


class OutboundCallClient:
    """外呼 API 客户端（与 n9e_webhook_handler.py 保持同一请求结构）"""

    def __init__(
        self,
        api_url: Optional[str] = None,
        api_key: Optional[str] = None,
        timeout: int = 30,
        max_retries: int = 3,
    ) -> None:
        self.api_url = api_url or os.getenv(
            "OUTBOUND_CALL_API_URL", "https://out-call.sosovalue.io/api/v1/outbound-call"
        )
        self.api_key = api_key or os.getenv("OUTBOUND_CALL_API_KEY")
        self.timeout = timeout

        if not self.api_key:
            raise ValueError("API Key 未配置，请设置 OUTBOUND_CALL_API_KEY 环境变量")

        self.session = requests.Session()
        retry_strategy = Retry(
            total=max_retries,
            backoff_factor=1,
            status_forcelist=[429, 500, 502, 503, 504],
            allowed_methods=["POST"],
        )
        adapter = HTTPAdapter(max_retries=retry_strategy)
        self.session.mount("https://", adapter)
        self.session.mount("http://", adapter)

    def call(self, *, mobile: str, cust_name: str, region: str, extended_fields: dict) -> dict:
        if not extended_fields:
            raise ValueError("extendedFields 不能为空")

        headers = {
            "Content-Type": "application/json",
            "X-Api-Key": self.api_key,
        }
        payload = {
            "mobile": mobile,
            "custName": cust_name,
            "region": region,
            "extendedFields": extended_fields,
        }

        logger.info("发起电话告警: %s (%s)", cust_name, mobile)
        logger.debug("请求参数: %s", json.dumps(payload, ensure_ascii=False))

        resp = self.session.post(self.api_url, headers=headers, json=payload, timeout=self.timeout)
        try:
            resp.raise_for_status()
        except requests.HTTPError as e:
            # 把 4xx/5xx 的响应内容打出来，便于排查（常见：API Key 错/权限不足/IP 白名单）
            try:
                resp_body: Any = resp.json()
            except Exception:
                resp_body = (resp.text or "")[:4000]

            err = {
                "code": -1,
                "error": "outbound_call_http_error",
                "message": str(e),
                "http_status": resp.status_code,
                "response": resp_body,
            }
            logger.error("外呼 API 调用失败: %s", json.dumps(err, ensure_ascii=False))
            return err

        # 成功响应
        try:
            return resp.json()
        except Exception:
            return {"code": -1, "error": "invalid_json_response", "http_status": resp.status_code, "response": resp.text}


class LarkBotClient:
    """
    Lark 群机器人 Webhook 客户端（可选）。
    - 通过环境变量 LARK_WEBHOOK_URL 配置
    - 支持在卡片里 @ 指定人员（需要联系人配置里提供 lark_user_id）
    """

    def __init__(self, webhook_url: Optional[str] = None, timeout: int = 10) -> None:
        self.webhook_url = webhook_url or os.getenv("LARK_WEBHOOK_URL", "").strip()
        self.timeout = timeout

    def enabled(self) -> bool:
        return bool(self.webhook_url)

    @staticmethod
    def _format_number(v: Any) -> str:
        if v is None:
            return "-"
        try:
            fv = float(v)
            if fv.is_integer():
                return str(int(fv))
            return f"{fv:.3f}".rstrip("0").rstrip(".")
        except Exception:
            return str(v)

    @staticmethod
    def _localize_level(level: str) -> tuple[str, str]:
        """
        返回 (中文级别, header template)
        """
        level = (level or "").upper()
        if level == "CRITICAL":
            return "紧急", "red"
        if level in ("WARN", "WARNING"):
            return "警告", "orange"
        if level in ("INFO", "OK"):
            return "信息", "blue"
        return level or "告警", "blue"

    @staticmethod
    def _localize_statistics(stat: Any) -> str:
        s = str(stat or "")
        return {
            "Average": "平均值",
            "Maximum": "最大值",
            "Minimum": "最小值",
            "Value": "当前值",
        }.get(s, s or "统计值")

    @staticmethod
    def _operator_symbol(op: Any) -> str:
        s = str(op or "")
        return {
            "GreaterThanOrEqualToThreshold": ">=",
            "GreaterThanThreshold": ">",
            "LessThanOrEqualToThreshold": "<=",
            "LessThanThreshold": "<",
            "EqualToThreshold": "==",
            "NotEqualToThreshold": "!=",
        }.get(s, "")

    @staticmethod
    def _infer_unit(metric_name: str, value: Any, threshold: Any, expression: Any) -> str:
        """
        粗略推断是否为百分比（%）。
        规则保守：只有在“看起来像利用率/使用率”且数值处于 0~100 时才加 %。
        """
        try:
            fv = float(value) if value is not None else None
            ft = float(threshold) if threshold is not None else None
        except Exception:
            fv, ft = None, None

        metric = (metric_name or "").lower()
        expr = str(expression or "")

        if "%" in expr:
            return "%"

        looks_like_percent_metric = any(
            key in metric for key in ("util", "utilization", "usage", "percent", "memoryusage", "cpuutilization")
        )
        in_0_100 = (fv is None or 0 <= fv <= 100) and (ft is None or 0 <= ft <= 100)
        if looks_like_percent_metric and in_0_100:
            return "%"
        return ""

    @staticmethod
    def _build_instance_summary(kvs: list[tuple[str, str]]) -> str:
        if not kvs:
            return ""
        prefer = ["podName", "clusterId", "warehouseName", "instanceName", "instanceId", "nodeId"]
        ordered: list[tuple[str, str]] = []
        seen: set[str] = set()
        for k in prefer:
            for kk, vv in kvs:
                if kk == k and kk not in seen:
                    ordered.append((kk, vv))
                    seen.add(kk)
        # 不足则补齐到 3 个
        for kk, vv in kvs:
            if kk in seen:
                continue
            ordered.append((kk, vv))
            seen.add(kk)
            if len(ordered) >= 3:
                break
        s = "，".join([f"{k}={v}" for k, v in ordered])
        return f"实例：{s}"

    @staticmethod
    def _build_condition_text(raw: dict, *, threshold_text: str, unit: str) -> str:
        esc = raw.get("escalation") or {}
        if not isinstance(esc, dict):
            return "-"
        times = esc.get("times")
        statistics = esc.get("statistics")
        compare_op = esc.get("comparisonOperator")
        expression = esc.get("expression")

        lines: list[str] = []
        if times not in (None, "", "null"):
            lines.append(f"连续满足{times}次")

        stat_cn = LarkBotClient._localize_statistics(statistics)
        sym = LarkBotClient._operator_symbol(compare_op)
        if sym and threshold_text != "-":
            lines.append(f"{stat_cn}{sym}{threshold_text}")
        elif expression:
            lines.append(str(expression))
        if not lines:
            return str(expression or "-")
        # 卡片里按“实例名称”那种更紧凑布局：同一行展示
        return "，".join(lines)

    @staticmethod
    def _extract_instance_kv(raw: dict) -> list[tuple[str, str]]:
        """
        从云监控原始事件里提取“实例信息/维度信息”，用于在 Lark 卡片里展示。
        覆盖你给的样例：
        - EMR: podName / clusterId / warehouseName
        - polardb: clusterId / instanceId / nodeId
        - KVstore/MongoDB/RDS 等: instance.instanceName / instanceId / nodeId
        """
        kvs: list[tuple[str, str]] = []

        # 1) 直接在顶层的维度字段
        for k in ("podName", "clusterId", "warehouseName", "deploymentId", "workspace", "namespace", "nodeId"):
            v = raw.get(k)
            if v not in (None, "", "null"):
                kvs.append((k, str(v)))

        # 2) instance 结构（KVstore/MongoDB/RDS 常见）
        inst = raw.get("instance")
        if isinstance(inst, dict):
            inst_name = inst.get("instanceName")
            if inst_name:
                kvs.append(("instanceName", str(inst_name)))
            inst_id = inst.get("instanceId") or inst.get("resource")
            if inst_id:
                kvs.append(("instanceId", str(inst_id)))

        # 3) 一些常见的实例标识（放到末尾）
        instance_id = raw.get("instanceId")
        if instance_id and not any(k == "instanceId" for k, _ in kvs):
            kvs.append(("instanceId", str(instance_id)))

        # 去重（保留首次出现）
        seen: set[tuple[str, str]] = set()
        uniq: list[tuple[str, str]] = []
        for k, v in kvs:
            key = (k, v)
            if key in seen:
                continue
            seen.add(key)
            uniq.append((k, v))
        return uniq

    @staticmethod
    def _build_at_text(contacts: list[AlertContact]) -> str:
        """
        Lark 文本/卡片中的 at 语法（Lark 常用写法）：
          <at id="ou_xxx">Name</at>
        """
        parts: list[str] = []
        for c in contacts:
            if c.lark_user_id:
                parts.append(f'<at id="{c.lark_user_id}">{c.name}</at>')
        return " ".join(parts)

    @staticmethod
    def _format_duration(raw: dict) -> str:
        """
        尽量生成“持续时间”：
        - 优先用 timeMetrics.notify_in_time - timestamp（毫秒）
        - 若缺字段，返回 "-"
        """
        tm = raw.get("timeMetrics")
        notify_ms = tm.get("notify_in_time") if isinstance(tm, dict) else None
        start_ms = raw.get("timestamp")

        try:
            if notify_ms is None or start_ms is None:
                return "-"
            delta_ms = int(notify_ms) - int(start_ms)
            if delta_ms <= 0:
                return "-"
            total_seconds = int(delta_ms / 1000)
            minutes = int(total_seconds / 60)
            seconds = total_seconds % 60
            if minutes <= 0:
                return f"{seconds}秒"
            if seconds == 0:
                return f"{minutes}分钟"
            return f"{minutes}分钟{seconds}秒"
        except Exception:
            return "-"

    def send_alert(self, *, group: str, contacts: list[AlertContact], parsed: dict, raw: dict) -> None:
        if not self.enabled():
            return

        agg = parsed.get("_agg") if isinstance(parsed, dict) else None
        # agg 结构（由去重/聚合层写入）：
        # {
        #   "enabled": bool,
        #   "fingerprint": str,
        #   "window_seconds": int,
        #   "count": int,
        #   "instances": list[str],
        #   "suppressed": bool,
        # }

        is_recovered = bool(parsed.get("is_recovered") is True)
        # 恢复卡片：统一展示为 OK/恢复（绿色）
        if is_recovered:
            level = "OK"
            level_cn, template = "恢复", "green"
        else:
            level = str(raw.get("curLevel") or raw.get("triggerLevel") or raw.get("level") or "").upper() or "ALERT"
            level_cn, template = self._localize_level(level)
        title = f"【{level_cn}/{level}】云监控告警"

        product = str(raw.get("product") or "unknown")
        rule_name = str(raw.get("ruleName") or raw.get("alertName") or "unknown")
        metric = str(raw.get("metricName") or "N/A")
        value = raw.get("Average")
        if value is None:
            value = raw.get("Value")
        esc = raw.get("escalation") or {}
        threshold = esc.get("threshold") if isinstance(esc, dict) else None
        times = esc.get("times") if isinstance(esc, dict) else None

        at_text = self._build_at_text(contacts)
        if at_text:
            logger.info("Lark @ 内容: %s", at_text)

        instance_kv = self._extract_instance_kv(raw)
        duration = self._format_duration(raw)
        instance_summary = self._build_instance_summary(instance_kv)

        # 告警折叠（同类合并）展示：如果开启了去重窗口，则在卡片里增加合并统计与实例列表
        agg_lines: list[str] = []
        if isinstance(agg, dict) and agg.get("enabled"):
            try:
                cnt = int(agg.get("count") or 0)
            except Exception:
                cnt = 0
            try:
                w = int(agg.get("window_seconds") or 0)
            except Exception:
                w = 0
            insts = agg.get("instances") or []
            if cnt > 1:
                agg_lines.append(f"**同类折叠**：{w} 秒窗口内累计 {cnt} 条")
            elif w > 0:
                agg_lines.append(f"**同类折叠**：已开启（窗口 {w} 秒）")
            if insts:
                # Lark 卡片里不要太长：这里只展示最多 20 行（上层也会限制）
                shown = insts[:20]
                if len(insts) > len(shown):
                    shown.append(f"...（共 {len(insts)} 个实例）")
                agg_lines.append("**涉及实例**：\n" + "\n".join([f"- {x}" for x in shown]))

        # 单位/数值格式
        unit = self._infer_unit(metric, value, threshold, esc.get("expression") if isinstance(esc, dict) else None)
        value_text = self._format_number(value) + unit
        threshold_text = self._format_number(threshold) + unit

        # 告警条件（更贴近原生）
        condition_text = self._build_condition_text(raw, threshold_text=threshold_text, unit=unit)

        # 卡片最后一行：告警 -> 请处理；恢复 -> 已恢复
        if at_text:
            handle_label = "已恢复" if is_recovered else "请处理"
            handle_line = f"{handle_label}：{at_text}"
        else:
            handle_line = ""

        card = {
            "msg_type": "interactive",
            "card": {
                "config": {"wide_screen_mode": True},
                "header": {"template": template, "title": {"tag": "plain_text", "content": title}},
                "elements": [
                    {
                        "tag": "div",
                        "text": {
                            "tag": "lark_md",
                            "content": f"**分组**: {group}  **产品**: {product}",
                        },
                    },
                    {"tag": "hr"},
                    {"tag": "div", "text": {"tag": "lark_md", "content": f"**规则**\n{rule_name}"}},
                    *(
                        [
                            {
                                "tag": "div",
                                "text": {"tag": "lark_md", "content": f"**实例名称**\n{instance_summary}"},
                            }
                        ]
                        if instance_summary
                        else []
                    ),
                    {
                        "tag": "div",
                        "fields": [
                            {"is_short": True, "text": {"tag": "lark_md", "content": f"**指标**\n{metric}"}},
                            {"is_short": True, "text": {"tag": "lark_md", "content": f"**当前值**\n{value_text}"}},
                            {
                                "is_short": True,
                                "text": {"tag": "lark_md", "content": f"**阈值**\n{threshold_text}"},
                            },
                            {
                                "is_short": True,
                                "text": {"tag": "lark_md", "content": f"**次数/持续**\n{times} / {duration}"},
                            },
                        ],
                    },
                    *(
                        [
                            {"tag": "div", "text": {"tag": "lark_md", "content": "\n\n".join(agg_lines)}},
                            {"tag": "hr"},
                        ]
                        if agg_lines
                        else []
                    ),
                    {
                        "tag": "div",
                        "text": {
                            "tag": "lark_md",
                            "content": f"**告警条件**\n{condition_text}",
                        },
                    },
                    {"tag": "hr"},
                    {
                        "tag": "div",
                        "text": {
                            "tag": "lark_md",
                            "content": f"**告警内容**\n{parsed.get('server')}",
                        },
                    },
                    {
                        "tag": "action",
                        "actions": [
                            {
                                "tag": "button",
                                "text": {"tag": "plain_text", "content": "查看云监控"},
                                "type": "primary",
                                "url": "https://cms.console.aliyun.com/",
                            }
                        ],
                    },
                    {
                        "tag": "note",
                        "elements": [
                            {"tag": "lark_md", "content": f"时间: {parsed.get('time')} (北京时间)"},
                        ],
                    },
                    *(
                        [
                            {
                                "tag": "note",
                                "elements": [{"tag": "lark_md", "content": handle_line}],
                            }
                        ]
                        if handle_line
                        else []
                    ),
                ],
            },
        }

        try:
            resp = requests.post(self.webhook_url, json=card, timeout=self.timeout)
            if resp.status_code >= 400:
                logger.error(
                    "Lark 通知失败: status=%s body=%s", resp.status_code, (resp.text or "")[:2000]
                )
        except Exception:
            logger.exception("Lark 通知异常")


class _JsonStore:
    """
    best-effort 本地状态存储（默认写 /tmp）。
    - FC 容器复用时可跨多次调用生效
    - 冷启动/扩容/并发写入时可能丢状态（但用于“防爆屏”足够）
    """

    def __init__(self, path: str) -> None:
        self.path = path

    def load(self) -> dict:
        try:
            if not self.path:
                return {}
            if not os.path.exists(self.path):
                return {}
            with open(self.path, "r", encoding="utf-8") as f:
                data = json.load(f)
            return data if isinstance(data, dict) else {}
        except Exception:
            return {}

    def save(self, data: dict) -> None:
        if not self.path:
            return
        try:
            os.makedirs(os.path.dirname(self.path), exist_ok=True)
        except Exception:
            # /tmp 根路径时 dirname 可能为空
            pass
        try:
            d = data if isinstance(data, dict) else {}
            tmp_dir = os.path.dirname(self.path) or "/tmp"
            with tempfile.NamedTemporaryFile("w", delete=False, dir=tmp_dir, encoding="utf-8") as tf:
                json.dump(d, tf, ensure_ascii=False, separators=(",", ":"))
                tf.flush()
                os.fsync(tf.fileno())
                tmp_name = tf.name
            os.replace(tmp_name, self.path)
        except Exception:
            # best-effort：失败就忽略
            try:
                if "tmp_name" in locals() and tmp_name and os.path.exists(tmp_name):
                    os.remove(tmp_name)
            except Exception:
                pass


def _split_csv_list(s: str) -> list[str]:
    return [x.strip() for x in (s or "").split(",") if x.strip()]


def _safe_str(v: Any) -> str:
    if v is None:
        return ""
    try:
        return str(v)
    except Exception:
        return ""


def _extract_dim_map(raw: dict, dim_keys: list[str]) -> dict[str, str]:
    """
    从 raw 里抽取维度（用于生成同类告警指纹）。
    - 会尝试同时读取顶层字段、instance 字段、dimensions 字段（如果存在）
    """
    out: dict[str, str] = {}
    if not isinstance(raw, dict):
        return out

    # 1) 顶层
    for k in dim_keys:
        if k in raw:
            v = raw.get(k)
            if v not in (None, "", "null"):
                out[k] = _safe_str(v).strip()

    # 2) instance 结构
    inst = raw.get("instance")
    if isinstance(inst, dict):
        for k in dim_keys:
            if k in inst and k not in out:
                v = inst.get(k)
                if v not in (None, "", "null"):
                    out[k] = _safe_str(v).strip()
        # 兼容常见命名
        if "instanceId" in dim_keys and "instanceId" not in out:
            v = inst.get("resource") or inst.get("instanceId")
            if v not in (None, "", "null"):
                out["instanceId"] = _safe_str(v).strip()
        if "instanceName" in dim_keys and "instanceName" not in out:
            v = inst.get("instanceName")
            if v not in (None, "", "null"):
                out["instanceName"] = _safe_str(v).strip()

    # 3) dimensions 结构（如果云监控事件提供）
    dims = raw.get("dimensions") or raw.get("Dimensions")
    if isinstance(dims, dict):
        for k in dim_keys:
            if k in dims and k not in out:
                v = dims.get(k)
                if v not in (None, "", "null"):
                    out[k] = _safe_str(v).strip()

    return out


def _build_lark_fingerprint(raw: dict) -> tuple[str, dict[str, str]]:
    """
    生成同类告警指纹：
    - 固定维度：product + ruleName + metricName + level
    - 可选维度：由 LARK_DEDUP_DIM_KEYS 指定（白名单）；并可用 LARK_DEDUP_IGNORE_DIM_KEYS 忽略（黑名单）
    """
    product = _safe_str(raw.get("product")).strip()
    rule_name = _safe_str(raw.get("ruleName") or raw.get("alertName")).strip()
    metric = _safe_str(raw.get("metricName")).strip()
    level = _safe_str(raw.get("curLevel") or raw.get("triggerLevel") or raw.get("level")).strip().upper()

    # 默认维度集合：尽量保留“集群/业务”维度，默认忽略“实例/节点/pod”以实现折叠
    default_dim_keys = [
        "clusterId",
        "warehouseName",
        "deploymentId",
        "workspace",
        "namespace",
        "podName",
        "nodeId",
        "instanceId",
        "instanceName",
    ]

    dim_keys = _split_csv_list(os.getenv("LARK_DEDUP_DIM_KEYS", "").strip()) or default_dim_keys
    ignore_keys = set(_split_csv_list(os.getenv("LARK_DEDUP_IGNORE_DIM_KEYS", "podName,nodeId,instanceId,instanceName")))

    dim_map = _extract_dim_map(raw, dim_keys)
    for k in list(dim_map.keys()):
        if k in ignore_keys:
            dim_map.pop(k, None)

    # 把维度稳定排序，构造指纹原文
    dim_part = "|".join([f"{k}={dim_map[k]}" for k in sorted(dim_map.keys()) if dim_map[k]])
    base = f"product={product}|rule={rule_name}|metric={metric}|level={level}"
    raw_fp = base + ("|" + dim_part if dim_part else "")
    fp = hashlib.sha1(raw_fp.encode("utf-8")).hexdigest()
    return fp, {"base": base, "dims": dim_part}


def _extract_instance_label(raw: dict) -> str:
    """
    用于“合并统计”里展示的实例标识（尽量可读）。
    """
    if not isinstance(raw, dict):
        return ""
    # 优先：podName/instance.instanceName/instanceName
    for k in ("podName", "instanceName", "instanceId", "nodeId"):
        v = raw.get(k)
        if v not in (None, "", "null"):
            return _safe_str(v).strip()
    inst = raw.get("instance")
    if isinstance(inst, dict):
        v = inst.get("instanceName") or inst.get("instanceId") or inst.get("resource")
        if v not in (None, "", "null"):
            return _safe_str(v).strip()
    # 再兜底：clusterId/warehouseName
    for k in ("clusterId", "warehouseName"):
        v = raw.get(k)
        if v not in (None, "", "null"):
            return _safe_str(v).strip()
    return ""


def _dedup_and_aggregate_for_lark(parsed: dict, raw: dict) -> tuple[bool, dict]:
    """
    返回 (should_send_lark, agg_info)
    - should_send_lark: 是否允许发送本次 Lark 卡片
    - agg_info: 会写入 parsed["_agg"]，用于卡片展示合并统计
    """
    try:
        window = int(os.getenv("LARK_DEDUP_WINDOW_SECONDS", "0"))
    except Exception:
        window = 0
    try:
        ttl = int(os.getenv("LARK_DEDUP_TTL_SECONDS", "86400"))
    except Exception:
        ttl = 86400
    store_path = os.getenv("LARK_DEDUP_STORE_PATH", "/tmp/aliyun_cloudmonitor_lark_dedup.json")
    try:
        max_instances = int(os.getenv("LARK_DEDUP_MAX_INSTANCES", "20"))
    except Exception:
        max_instances = 20
    # 可选：为了“同一时间点”更像一次合并，首条告警允许短暂缓冲几秒，等待其他实例的同类告警写入同一指纹。
    # best-effort：仅对同一容器内复用的 /tmp 状态更有效。
    try:
        initial_delay_seconds = float(os.getenv("LARK_DEDUP_INITIAL_DELAY_SECONDS", "0"))
    except Exception:
        initial_delay_seconds = 0.0
    # 可选：窗口内周期性重发“汇总卡片”（仍然只会按间隔发少量卡片，避免刷屏）。
    try:
        resend_seconds = int(os.getenv("LARK_DEDUP_RESEND_SECONDS", "0"))
    except Exception:
        resend_seconds = 0
    try:
        resend_min_increment = int(os.getenv("LARK_DEDUP_RESEND_MIN_INCREMENT", "1"))
    except Exception:
        resend_min_increment = 1

    if window <= 0:
        return True, {"enabled": False}
    if not isinstance(raw, dict):
        return True, {"enabled": True, "window_seconds": window, "count": 1, "instances": []}

    now = int(time.time())
    fp, fp_meta = _build_lark_fingerprint(raw)
    label = _extract_instance_label(raw)

    store = _JsonStore(store_path)
    data = store.load()
    # data: {fp: {"first": int, "last": int, "count": int, "instances": [str], "last_sent": int, "last_sent_count": int}}
    if not isinstance(data, dict):
        data = {}

    # 清理过期
    if ttl > 0:
        expired = []
        for k, v in data.items():
            if not isinstance(v, dict):
                expired.append(k)
                continue
            last = v.get("last")
            try:
                last_i = int(last)
            except Exception:
                expired.append(k)
                continue
            if now - last_i > ttl:
                expired.append(k)
        for k in expired:
            data.pop(k, None)

    entry = data.get(fp)
    if not isinstance(entry, dict):
        entry = {}

    try:
        last = int(entry.get("last") or 0)
    except Exception:
        last = 0
    new_window = (last == 0) or (now - last > window)

    if new_window:
        # 新窗口：默认允许发送一次卡片（并把 last_sent 先写进去，避免并发触发多次发送）
        entry = {
            "first": now,
            "last": now,
            "count": 1,
            "instances": [],
            "last_sent": now,
            "last_sent_count": 1,
        }
        if label:
            entry["instances"] = [label]
        data[fp] = entry
        store.save(data)
        # 首条缓冲：等待短时间后再读取一次聚合结果，用于卡片里展示“这一波”同类告警涉及的实例列表/次数
        if initial_delay_seconds and initial_delay_seconds > 0:
            try:
                # 安全上限，避免误配导致函数超时
                time.sleep(min(initial_delay_seconds, 10.0))
                data2 = store.load()
                e2 = data2.get(fp) if isinstance(data2, dict) else None
                if isinstance(e2, dict):
                    entry = e2
            except Exception:
                pass
        return True, {
            "enabled": True,
            "fingerprint": fp,
            "window_seconds": window,
            "count": int(entry.get("count") or 1),
            "instances": entry.get("instances", []),
            "suppressed": False,
            "fingerprint_meta": fp_meta,
            "first": entry.get("first"),
            "last": entry.get("last"),
            "last_sent": entry.get("last_sent"),
        }

    # 同一窗口内：累计并抑制
    try:
        cnt = int(entry.get("count") or 0)
    except Exception:
        cnt = 0
    cnt += 1
    entry["count"] = cnt
    entry["last"] = now
    insts = entry.get("instances")
    if not isinstance(insts, list):
        insts = []
    if label and label not in insts:
        if len(insts) < max_instances:
            insts.append(label)
        else:
            # 超过上限就不再增长（卡片里会展示“共 N 个实例”的提示由上层决定）
            pass
    entry["instances"] = insts

    # 周期性重发汇总卡片（可选）
    should_send = False
    try:
        last_sent = int(entry.get("last_sent") or 0)
    except Exception:
        last_sent = 0
    try:
        last_sent_count = int(entry.get("last_sent_count") or 0)
    except Exception:
        last_sent_count = 0
    if resend_seconds > 0 and (now - last_sent >= resend_seconds):
        inc = cnt - last_sent_count
        if inc >= max(1, resend_min_increment):
            should_send = True
            entry["last_sent"] = now
            entry["last_sent_count"] = cnt
    data[fp] = entry
    store.save(data)

    return should_send, {
        "enabled": True,
        "fingerprint": fp,
        "window_seconds": window,
        "count": cnt,
        "instances": insts,
        "suppressed": not should_send,
        "fingerprint_meta": fp_meta,
        "first": entry.get("first"),
        "last": entry.get("last"),
        "last_sent": entry.get("last_sent"),
    }


def _should_trigger_voice_dedup(parsed: dict, raw: dict) -> tuple[bool, dict]:
    """
    语音防风暴（可选，默认关闭）：
    - VOICE_DEDUP_WINDOW_SECONDS > 0 时，同类告警在窗口内只触发一次语音
    """
    try:
        window = int(os.getenv("VOICE_DEDUP_WINDOW_SECONDS", "0"))
    except Exception:
        window = 0
    if window <= 0:
        return True, {"enabled": False}
    store_path = os.getenv("VOICE_DEDUP_STORE_PATH", "/tmp/aliyun_cloudmonitor_voice_dedup.json")
    try:
        ttl = int(os.getenv("VOICE_DEDUP_TTL_SECONDS", "86400"))
    except Exception:
        ttl = 86400

    if not isinstance(raw, dict):
        return True, {"enabled": True, "window_seconds": window, "suppressed": False}

    now = int(time.time())
    fp, _ = _build_lark_fingerprint(raw)  # 复用同一套指纹规则，便于“按指标/规则折叠”
    store = _JsonStore(store_path)
    data = store.load()
    if not isinstance(data, dict):
        data = {}

    # 清理过期
    if ttl > 0:
        expired = []
        for k, v in data.items():
            if not isinstance(v, dict):
                expired.append(k)
                continue
            try:
                last_i = int(v.get("last") or 0)
            except Exception:
                expired.append(k)
                continue
            if now - last_i > ttl:
                expired.append(k)
        for k in expired:
            data.pop(k, None)

    entry = data.get(fp)
    if not isinstance(entry, dict):
        entry = {}
    try:
        last = int(entry.get("last") or 0)
    except Exception:
        last = 0
    if last == 0 or now - last > window:
        data[fp] = {"last": now, "count": int(entry.get("count") or 0) + 1}
        store.save(data)
        return True, {"enabled": True, "window_seconds": window, "suppressed": False, "fingerprint": fp}

    # 同窗口内抑制语音
    data[fp] = {"last": last, "count": int(entry.get("count") or 0) + 1}
    store.save(data)
    return False, {"enabled": True, "window_seconds": window, "suppressed": True, "fingerprint": fp}

def _json_loads_maybe(s: str) -> Any:
    try:
        return json.loads(s)
    except json.JSONDecodeError:
        return s


def _normalize_event(event: Any) -> dict:
    """
    兼容不同触发器传入的 event：
    - bytes / str: JSON 字符串
    - dict: 直接使用
    - body 包裹: {"body": "...json..."} 或 {"body": {...}}
    """
    if isinstance(event, (bytes, bytearray)):
        event = event.decode("utf-8", errors="replace")
    if isinstance(event, str):
        event = _json_loads_maybe(event)
    if not isinstance(event, dict):
        raise ValueError(f"无法识别的 event 类型: {type(event)}")

    # 兼容 API 网关 / HTTP 触发器
    if "body" in event:
        body = event.get("body")
        if isinstance(body, (bytes, bytearray)):
            body = body.decode("utf-8", errors="replace")
        if isinstance(body, str):
            body = _json_loads_maybe(body)
        if isinstance(body, dict):
            return body

    return event


def _parse_cloudmonitor(alert: dict) -> dict:
    """
    解析云监控事件，尽量兼容不同字段命名。

    常见字段：
    - alertState: ALERT / OK
    - triggerLevel: CRITICAL / WARN / INFO
    - alertName / ruleName
    - instanceName
    - metricName
    - curValue
    - timestamp: 毫秒时间戳（字符串/数字）
    """
    # 云监控不同产品/通道字段名可能不同：这里做兼容映射
    # - alertState / state: ALERT / OK
    # - triggerLevel / curLevel / level: CRITICAL / WARN / INFO
    alert_state = str(alert.get("alertState") or alert.get("state") or "ALERT").upper()
    trigger_level = str(alert.get("triggerLevel") or alert.get("curLevel") or alert.get("level") or "WARN").upper()

    # 恢复直接跳过（可通过环境变量开启恢复通知）
    notify_on_recovery = os.getenv("ALICLOUD_NOTIFY_ON_RECOVERY", "false").lower() == "true"
    # 恢复判定兼容：
    # - 部分云监控事件会给 alertState/state=OK
    # - 你们当前很多事件没有 alertState，恢复时可能是 curLevel/triggerLevel=OK
    is_recovered = alert_state == "OK" or trigger_level in ("OK", "RECOVERED", "RESOLVED")
    # 统一返回结构：即使是恢复，也返回完整字段，便于发送 Lark “恢复卡片”
    if is_recovered and not notify_on_recovery:
        return {"is_recovered": True}

    # 映射到 severity 数字
    if trigger_level == "CRITICAL":
        severity = Severity.CRITICAL
    elif trigger_level in ("WARN", "WARNING"):
        severity = Severity.WARNING
    else:
        severity = Severity.INFO

    # 构建 server 文本：优先用 summary/content/message（如果有），否则用规则/告警名拼接
    summary = alert.get("summary") or alert.get("content") or alert.get("message") or ""
    summary = str(summary).strip()

    alert_name = alert.get("alertName") or alert.get("ruleName") or "未知告警"
    # 有些产品只给 instanceId/clusterId 之类标识，这里都当作“实例”展示
    instance_name = (
        alert.get("instanceName")
        or alert.get("instanceId")
        or alert.get("clusterId")
        or alert.get("resourceId")
        or ""
    )
    metric_name = alert.get("metricName") or ""
    # 当前值字段兼容：curValue / value / Average（你贴的样例里是 Average）
    cur_value = alert.get("curValue")
    if cur_value is None:
        cur_value = alert.get("value")
    if cur_value is None:
        cur_value = alert.get("Average")

    if summary:
        server_desc = summary
    else:
        # 告警文案默认不拼 instanceId（你们的云监控里常见是 pi-xxxx 这类“不可读 ID”）
        # 如确实需要展示实例信息，可通过环境变量显式开启。
        include_instance = os.getenv("ALICLOUD_INCLUDE_INSTANCE_NAME", "false").lower() == "true"
        base = str(alert_name)
        if include_instance and instance_name:
            base = f"{instance_name}: {base}"
        server_desc = base

    if cur_value is not None and str(cur_value).strip() and str(cur_value).strip().upper() != "N/A":
        # 若 metricName 有值，带上当前值
        if metric_name:
            server_desc += f" (当前值: {cur_value})"
        else:
            server_desc += f" (当前值: {cur_value})"

    # 时间戳（云监控通常是毫秒）
    ts = alert.get("timestamp")
    alert_time = datetime.now(_CN_TZ).strftime("%Y-%m-%d %H:%M:%S")
    if ts is not None and str(ts).strip():
        try:
            ts_int = int(float(ts))
            if ts_int > 10_000_000_000:  # 毫秒
                ts_int = int(ts_int / 1000)
            dt = datetime.fromtimestamp(ts_int, tz=_CN_TZ)
            alert_time = dt.strftime("%Y-%m-%d %H:%M:%S")
        except (ValueError, TypeError):
            pass

    level_name = SEVERITY_NAMES.get(int(severity), "未知")
    return {
        "is_recovered": is_recovered,
        "severity": int(severity),
        "level_name": level_name,
        "server": server_desc,
        "time": alert_time,
        "raw": alert,
    }


def _load_contacts_from_env() -> list[AlertContact]:
    """
    从环境变量加载联系人配置：
      ALERT_CONTACTS="张三:13800138001:cn,李四:13800138002:cn"
    也可单独为云监控指定：
      ALICLOUD_ALERT_CONTACTS="..."
    """
    contacts_str = os.getenv("ALICLOUD_ALERT_CONTACTS", "").strip() or os.getenv("ALERT_CONTACTS", "").strip()
    contacts: list[AlertContact] = []
    if not contacts_str:
        return contacts

    for item in contacts_str.split(","):
        parts = [p.strip() for p in item.strip().split(":") if p.strip()]
        if len(parts) < 2:
            continue
        name, mobile = parts[0], parts[1]
        region = parts[2] if len(parts) >= 3 else "cn"
        lark_user_id = parts[3] if len(parts) >= 4 else ""
        contacts.append(AlertContact(name=name, mobile=mobile, region=region, lark_user_id=lark_user_id))

    return contacts


def _split_csv_set(s: str) -> set[str]:
    return {x.strip() for x in (s or "").split(",") if x.strip()}


def _route_group_by_product(alert: dict) -> str:
    """
    根据 product 字段把告警路由到不同联系人分组：
    - middleware: polardb, KVstore, MongoDB, RDS, RocketMQ
    - bigdata: flink, EMR
    - other: 其他
    可通过环境变量覆盖产品列表：
      SOSO_MIDDLEWARE_PRODUCTS="polardb,KVstore,MongoDB,RDS,RocketMQ"
      SOSO_BIGDATA_PRODUCTS="flink,EMR"
    """
    product = str(alert.get("product") or "").strip()
    middleware = _split_csv_set(os.getenv("SOSO_MIDDLEWARE_PRODUCTS", "polardb,KVstore,MongoDB,RDS,RocketMQ"))
    bigdata = _split_csv_set(os.getenv("SOSO_BIGDATA_PRODUCTS", "flink,EMR"))

    if product in middleware:
        return "soso-middleware"
    if product in bigdata:
        return "soso-bigdata"
    return "soso-other"


def _load_contacts_for_group(group: str) -> list[AlertContact]:
    """
    按分组加载联系人（格式与 ALERT_CONTACTS 相同）：
      ALICLOUD_ALERT_CONTACTS_MIDDLEWARE="samson:138...:cn,vincent:138...:cn"
      ALICLOUD_ALERT_CONTACTS_BIGDATA="..."
      ALICLOUD_ALERT_CONTACTS_OTHER="..."
    兼容旧配置：
      ALICLOUD_ALERT_CONTACTS / ALERT_CONTACTS
    """
    if group == "soso-middleware":
        contacts_str = os.getenv("ALICLOUD_ALERT_CONTACTS_MIDDLEWARE", "").strip()
    elif group == "soso-bigdata":
        contacts_str = os.getenv("ALICLOUD_ALERT_CONTACTS_BIGDATA", "").strip()
    else:
        contacts_str = os.getenv("ALICLOUD_ALERT_CONTACTS_OTHER", "").strip()

    # 兼容旧配置：如果对应组没配，回退到通用联系人
    if not contacts_str:
        contacts_str = os.getenv("ALICLOUD_ALERT_CONTACTS", "").strip() or os.getenv("ALERT_CONTACTS", "").strip()

    contacts: list[AlertContact] = []
    if not contacts_str:
        return contacts

    for item in contacts_str.split(","):
        parts = [p.strip() for p in item.strip().split(":") if p.strip()]
        if len(parts) < 2:
            continue
        name, mobile = parts[0], parts[1]
        region = parts[2] if len(parts) >= 3 else "cn"
        lark_user_id = parts[3] if len(parts) >= 4 else ""
        contacts.append(AlertContact(name=name, mobile=mobile, region=region, lark_user_id=lark_user_id))

    return contacts


def _should_trigger_voice(severity: int, is_recovered: bool) -> bool:
    if is_recovered:
        return False
    max_sev = int(os.getenv("VOICE_ALERT_MAX_SEVERITY", "1"))
    return int(severity) <= max_sev


def handler(event, context):  # noqa: ARG001
    """
    阿里云函数计算（FC）入口。

    绑定方式（参考）：
    - 运行时：Python 3.x
    - 入口：aliyun_cloudmonitor_fc.handler
    - 环境变量：
        OUTBOUND_CALL_API_KEY=...
        ALERT_CONTACTS=张三:138...,李四:...
        VOICE_ALERT_MAX_SEVERITY=1
        LOG_LEVEL=INFO/DEBUG
    """
    try:
        webhook_data = _normalize_event(event)
        logger.debug("收到云监控事件: %s", json.dumps(webhook_data, ensure_ascii=False))

        parsed = _parse_cloudmonitor(webhook_data)
        logger.info(
            "告警解析结果: level=%s severity=%s is_recovered=%s",
            parsed.get("level_name"),
            parsed.get("severity"),
            parsed.get("is_recovered"),
        )
        # 恢复通知：当 ALICLOUD_NOTIFY_ON_RECOVERY=true 时，发送 Lark “恢复卡片”，但不触发语音
        if parsed.get("is_recovered"):
            notify_on_recovery = os.getenv("ALICLOUD_NOTIFY_ON_RECOVERY", "false").lower() == "true"
            if notify_on_recovery:
                group = _route_group_by_product(webhook_data)
                contacts = _load_contacts_for_group(group)
                lark = LarkBotClient()
                if contacts and lark.enabled():
                    lark.send_alert(group=group, contacts=contacts, parsed=parsed, raw=webhook_data)
            return {
                "success": True,
                "message": "告警已恢复，已跳过语音通知（ALICLOUD_NOTIFY_ON_RECOVERY=true 时会发送恢复卡片）",
            }

        if not _should_trigger_voice(parsed["severity"], parsed["is_recovered"]):
            logger.info("告警未达到语音阈值，跳过外呼: severity=%s", parsed["severity"])
            return {
                "success": True,
                "message": "未达到语音告警阈值，已跳过",
                "severity": parsed["severity"],
            }

        group = _route_group_by_product(webhook_data)
        logger.info("联系人分组路由: product=%s group=%s", webhook_data.get("product"), group)

        contacts = _load_contacts_for_group(group)
        if not contacts:
            return {
                "success": False,
                "message": "未配置联系人（按分组或通用联系人均未配置）",
                "group": group,
            }

        # 可选：发送 Lark 告警（只要配置了 LARK_WEBHOOK_URL 就会启用）
        # 默认只在“触发语音”时发送；如需所有级别都发，可设置 LARK_NOTIFY_ON_ALL_LEVELS=true
        # 支持同类告警折叠/去重（LARK_DEDUP_WINDOW_SECONDS > 0）
        notify_on_all = os.getenv("LARK_NOTIFY_ON_ALL_LEVELS", "false").lower() == "true"
        lark_dedup = {"enabled": False}
        if notify_on_all or _should_trigger_voice(parsed["severity"], parsed["is_recovered"]):
            lark = LarkBotClient()
            if lark.enabled():
                should_send_lark, lark_dedup = _dedup_and_aggregate_for_lark(parsed, webhook_data)
                parsed["_agg"] = lark_dedup
                if should_send_lark:
                    lark.send_alert(group=group, contacts=contacts, parsed=parsed, raw=webhook_data)
                else:
                    logger.info(
                        "Lark 卡片已折叠抑制: window=%ss count=%s fp=%s",
                        lark_dedup.get("window_seconds"),
                        lark_dedup.get("count"),
                        (lark_dedup.get("fingerprint") or "")[:12],
                    )

        # 语音折叠/去重（可选，默认关闭）
        should_send_voice, voice_dedup = _should_trigger_voice_dedup(parsed, webhook_data)
        if not should_send_voice:
            return {
                "success": True,
                "message": "同类告警语音已折叠抑制（防风暴）",
                "group": group,
                "lark": {"sent": bool(lark_dedup and not lark_dedup.get("suppressed")), "dedup": lark_dedup},
                "voice": {"sent": False, "dedup": voice_dedup},
            }

        client = OutboundCallClient()
        results: list[dict] = []
        for c in contacts:
            ext = {
                "server": parsed["server"],
                "level": parsed["level_name"],
                "time": parsed["time"],
                "name": c.name,
            }
            # 兼容某些外呼模板常用字段（不影响现有字段）
            ext.setdefault("content", ext["server"])

            resp = client.call(mobile=c.mobile, cust_name=c.name, region=c.region, extended_fields=ext)
            ok = resp.get("code") == 0
            results.append({"contact": c.name, "mobile": c.mobile, "success": ok, "response": resp})

        ok_count = sum(1 for r in results if r["success"])
        return {
            "success": ok_count > 0,
            "message": f"成功通知 {ok_count}/{len(results)} 个联系人",
            "calls": results,
            "lark": {"sent": bool(lark_dedup and not lark_dedup.get("suppressed")), "dedup": lark_dedup},
            "voice": {"sent": True, "dedup": voice_dedup},
        }
    except Exception as e:
        logger.exception("处理云监控告警失败")
        return {"success": False, "message": str(e)}

