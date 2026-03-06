#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
夜莺(N9E) Webhook 告警处理器
用于接收夜莺的告警回调，当告警等级为一级告警时，发送语音告警

部署方式：
- Kubernetes (推荐部署在 n9e 命名空间)
"""

import json
import logging
import os
from datetime import datetime
from typing import Optional, Any
from dataclasses import dataclass
from enum import IntEnum
import re

import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry
from flask import Flask, request, jsonify

# 配置日志
logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO"),
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)


class N9ESeverity(IntEnum):
    """
    夜莺告警级别
    1 = 一级告警 (Critical/灾难)
    2 = 二级告警 (Warning/警告)  
    3 = 三级告警 (Info/信息)
    """
    CRITICAL = 1
    WARNING = 2
    INFO = 3


# 告警级别显示名称映射
SEVERITY_NAMES = {
    1: "灾难",
    2: "警告",
    3: "信息"
}


@dataclass
class AlertContact:
    """告警联系人配置"""
    name: str
    mobile: str
    region: str = "cn"


class OutboundCallClient:
    """电话告警 API 客户端"""

    def __init__(
        self,
        api_url: str = None,
        api_key: str = None,
        timeout: int = 30,
        max_retries: int = 3
    ):
        self.api_url = api_url or os.getenv(
            "OUTBOUND_CALL_API_URL",
            "https://out-call.sosovalue.io/api/v1/outbound-call"
        )
        self.api_key = api_key or os.getenv("OUTBOUND_CALL_API_KEY")
        self.timeout = timeout

        if not self.api_key:
            logger.warning("API Key 未配置，请设置 OUTBOUND_CALL_API_KEY 环境变量")

        # 配置重试策略
        self.session = requests.Session()
        retry_strategy = Retry(
            total=max_retries,
            backoff_factor=1,
            status_forcelist=[429, 500, 502, 503, 504],
            allowed_methods=["POST"]
        )
        adapter = HTTPAdapter(max_retries=retry_strategy)
        self.session.mount("https://", adapter)
        self.session.mount("http://", adapter)

    def call(
        self,
        mobile: str,
        cust_name: str,
        region: str = "cn",
        extended_fields: dict = None
    ) -> dict:
        """
        发起电话告警

        Args:
            mobile: 手机号码
            cust_name: 客户名称
            region: 区域 (cn/hk/us 等)
            extended_fields: 扩展字段，包含告警详情

        Returns:
            API 响应结果
        """
        if not self.api_key:
            raise ValueError("API Key 未配置")

        if not extended_fields:
            raise ValueError("extendedFields 不能为空")

        headers = {
            "Content-Type": "application/json",
            "X-Api-Key": self.api_key
        }

        payload = {
            "mobile": mobile,
            "custName": cust_name,
            "region": region,
            "extendedFields": extended_fields
        }

        try:
            logger.info(f"发起电话告警: {cust_name} ({mobile})")
            logger.debug(f"请求参数: {json.dumps(payload, ensure_ascii=False)}")
            
            response = self.session.post(
                self.api_url,
                headers=headers,
                json=payload,
                timeout=self.timeout
            )
            response.raise_for_status()
            result = response.json()

            if result.get("code") == 0:
                logger.info(f"电话告警成功: taskId={result.get('data', {}).get('taskId', 'N/A')}")
            else:
                logger.warning(f"电话告警返回非零状态: {result}")

            return result

        except requests.exceptions.RequestException as e:
            logger.error(f"电话告警请求失败: {e}")
            raise


class N9EWebhookHandler:
    """
    夜莺(N9E) Webhook 告警处理器
    
    夜莺 Webhook 告警格式 (v6/v7):
    [
        {
            "id": 123,
            "cate": "prometheus",
            "cluster": "default",
            "datasource_id": 1,
            "group_id": 1,
            "group_name": "默认分组",
            "hash": "xxx",
            "rule_id": 1,
            "rule_name": "CPU使用率过高",
            "rule_note": "告警说明",
            "severity": 1,
            "prom_for_duration": 60,
            "prom_ql": "...",
            "prom_eval_interval": 15,
            "callbacks": ["http://..."],
            "runbook_url": "",
            "notify_recovered": 1,
            "notify_channels": ["email", "webhook"],
            "notify_groups": ["group1"],
            "notify_groups_obj": [...],
            "target_ident": "server-01",
            "target_note": "",
            "trigger_time": 1640000000,
            "trigger_value": "95.5",
            "tags": {"instance": "10.0.0.1:9090"},
            "annotations": {"summary": "..."},
            "is_recovered": false,
            "notify_cur_number": 1,
            "first_trigger_time": 1640000000,
            "extra_config": {...}
        }
    ]
    """

    def __init__(self, call_client: OutboundCallClient, contacts: list[AlertContact] = None):
        self.call_client = call_client
        # 默认联系人（兜底联系人）
        self.contacts = contacts or self._load_contacts_from_env()
        # username -> {name,mobile,region} 映射表（按告警规则指派联系人）
        self.user_phone_map = self._load_user_phone_map_from_env()
        # 当规则里没指定联系人（或指定的都无法映射）时，是否回退到默认联系人
        self.fallback_to_default_contacts = os.getenv("N9E_FALLBACK_TO_DEFAULT_CONTACTS", "true").lower() == "true"

    def _load_contacts_from_env(self) -> list[AlertContact]:
        """从环境变量加载联系人配置"""
        # 格式: ALERT_CONTACTS="张三:13800138001:cn,李四:13800138002:cn"
        contacts_str = os.getenv("ALERT_CONTACTS", "")
        contacts = []

        if contacts_str:
            for contact_info in contacts_str.split(","):
                parts = contact_info.strip().split(":")
                if len(parts) >= 2:
                    contacts.append(AlertContact(
                        name=parts[0],
                        mobile=parts[1],
                        region=parts[2] if len(parts) > 2 else "cn"
                    ))
        
        return contacts

    def _load_user_phone_map_from_env(self) -> dict[str, dict[str, str]]:
        """
        从环境变量加载 username -> 联系人信息 的映射表

        环境变量：
          N9E_USERNAME_PHONE_MAP='{"samson":{"name":"Samson","mobile":"138...","region":"cn"}}'
          （兼容旧变量名 N9E_USER_PHONE_MAP）
        """
        raw = os.getenv("N9E_USERNAME_PHONE_MAP", "").strip()
        if not raw:
            raw = os.getenv("N9E_USER_PHONE_MAP", "").strip()
        if not raw:
            return {}

        try:
            data = json.loads(raw)
        except json.JSONDecodeError as e:
            logger.error(f"N9E_USERNAME_PHONE_MAP 不是合法 JSON: {e}")
            return {}

        if not isinstance(data, dict):
            logger.error("N9E_USERNAME_PHONE_MAP 必须是 JSON object（dict）")
            return {}

        # 只保留结构正确的项
        cleaned: dict[str, dict[str, str]] = {}
        for username, v in data.items():
            if not isinstance(username, str) or not username:
                continue
            if not isinstance(v, dict):
                continue
            mobile = str(v.get("mobile", "")).strip()
            if not mobile:
                continue
            cleaned[username] = {
                "name": str(v.get("name", "")).strip() or username,
                "mobile": mobile,
                "region": str(v.get("region", "cn")).strip() or "cn",
            }

        return cleaned

    def _extract_routing_usernames(self, alert_data: dict, annotations: dict) -> list[str]:
        """
        从告警中提取路由用户名列表（去重、保持顺序）

        支持两种字段前缀（便于兼容不同团队/模板习惯）：
        - alert_user1/alert_user2/...
        - call_user1/call_user2/...

        兼容两种写法：
        - annotations.alert_user1 = "samson" 或 annotations.call_user1 = "samson"
        - annotations.AnnotationsJSON = {"call_user1":"samson", "call_user2":"coin"} 或字符串 JSON
          （你们模板里用的是 $event.AnnotationsJSON.xxx）
        """
        candidates: dict[str, Any] = {}

        # 1) annotations 直接带 alert_userN
        if isinstance(annotations, dict):
            candidates.update(annotations)

        # 2) AnnotationsJSON（可能是 dict 或 JSON 字符串）
        aj = None
        if isinstance(annotations, dict):
            aj = annotations.get("AnnotationsJSON")
        if aj is None and isinstance(alert_data, dict):
            # 有些实现可能把它放在顶层
            aj = alert_data.get("AnnotationsJSON")

        if isinstance(aj, dict):
            candidates.update(aj)
        elif isinstance(aj, str) and aj.strip():
            try:
                parsed = json.loads(aj)
                if isinstance(parsed, dict):
                    candidates.update(parsed)
            except json.JSONDecodeError:
                # 忽略非法 JSON
                pass

        # 提取 (alert_user|call_user)\d+ 的值
        ordered_usernames: list[str] = []
        seen: set[str] = set()
        for k, v in candidates.items():
            if not isinstance(k, str):
                continue
            # 只识别 alert_userN / call_userN，避免和你们已有的 user1/user2（IM @ 用）冲突
            if not re.fullmatch(r"(alert_user|call_user)\d+", k):
                continue
            if v is None:
                continue
            username = str(v).strip()
            # 兼容用户误填：call_user1='samson' / call_user1="samson"
            if (len(username) >= 2) and ((username[0] == username[-1]) and username[0] in ("'", '"')):
                username = username[1:-1].strip()
            if not username:
                continue
            if username in seen:
                continue
            seen.add(username)
            ordered_usernames.append(username)

        return ordered_usernames

    def _get_contacts_for_alert(self, alert_data: dict, parsed_alert: dict) -> list[AlertContact]:
        """
        根据告警规则附加信息（alert_user1/alert_user2...）选择本次要拨打的联系人
        """
        annotations = parsed_alert.get("annotations", {}) or {}
        usernames = self._extract_routing_usernames(alert_data, annotations)

        # 未配置映射表：直接走默认联系人（保持兼容）
        if not self.user_phone_map:
            return self.contacts

        # 规则未指定任何 user：按开关决定是否回退默认联系人
        if not usernames:
            return self.contacts if self.fallback_to_default_contacts else []

        contacts: list[AlertContact] = []
        for username in usernames:
            info = self.user_phone_map.get(username)
            if not info:
                continue
            contacts.append(AlertContact(
                name=info.get("name", username),
                mobile=info.get("mobile", ""),
                region=info.get("region", "cn"),
            ))

        if contacts:
            return contacts

        return self.contacts if self.fallback_to_default_contacts else []

    def parse_alert(self, alert_data: dict) -> dict:
        """
        解析夜莺告警数据

        Args:
            alert_data: 单个告警事件数据

        Returns:
            解析后的告警信息
        """
        # 基础信息
        rule_name = alert_data.get("rule_name", "未知告警")
        rule_note = alert_data.get("rule_note", "")
        severity = alert_data.get("severity", 3)
        is_recovered = alert_data.get("is_recovered", False)
        # 夜莺有些事件可能不带 TargetIdent（或模板里渲染为空），这里做兜底
        target_ident = str(alert_data.get("target_ident", "") or "").strip()
        trigger_value = alert_data.get("trigger_value", "N/A")
        
        # 标签和注释
        tags = alert_data.get("tags", {}) or {}
        annotations = alert_data.get("annotations", {}) or {}
        
        # 格式化时间
        trigger_time = alert_data.get("trigger_time", 0)
        if trigger_time:
            try:
                dt = datetime.fromtimestamp(trigger_time)
                alert_time = dt.strftime("%Y-%m-%d %H:%M:%S")
            except (ValueError, TypeError):
                alert_time = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        else:
            alert_time = datetime.now().strftime("%Y-%m-%d %H:%M:%S")

        # 构建服务器描述
        # 优先使用 annotations 中的 summary，否则使用规则名称
        summary = annotations.get("summary", "")
        if summary:
            server_desc = str(summary)
        else:
            server_desc = str(rule_name)
        
        # 添加触发值
        if trigger_value and trigger_value != "N/A":
            server_desc += f" (当前值: {trigger_value})"

        # 获取告警级别名称
        level_name = SEVERITY_NAMES.get(severity, "未知")
        if is_recovered:
            level_name = "恢复"

        return {
            "rule_id": alert_data.get("rule_id"),
            "rule_name": rule_name,
            "severity": severity,
            "level_name": level_name,
            "is_recovered": is_recovered,
            "target_ident": target_ident,
            "server": server_desc,
            "time": alert_time,
            "trigger_value": trigger_value,
            "tags": tags,
            "annotations": annotations,
            "raw_data": alert_data
        }

    def should_trigger_voice_alert(self, parsed_alert: dict) -> bool:
        """
        判断是否需要触发语音告警
        
        规则：只有一级告警（severity=1）且未恢复时才触发语音告警
        """
        severity = parsed_alert.get("severity", 3)
        is_recovered = parsed_alert.get("is_recovered", False)
        
        # 只有一级告警且未恢复时才发送语音告警
        if severity == N9ESeverity.CRITICAL and not is_recovered:
            return True
        
        return False

    def handle_webhook(self, webhook_data) -> dict:
        """
        处理 Webhook 请求

        Args:
            webhook_data: 夜莺发送的 Webhook 数据 (可能是列表或单个对象)

        Returns:
            处理结果
        """
        # 夜莺 Webhook 可能发送数组或单个对象
        if isinstance(webhook_data, list):
            alerts = webhook_data
        else:
            alerts = [webhook_data]

        logger.info(f"收到夜莺告警: {len(alerts)} 条")
        
        results = []
        voice_alerts_sent = 0
        skipped_alerts = 0

        for alert in alerts:
            try:
                # 解析告警
                parsed_alert = self.parse_alert(alert)
                logger.info(
                    f"处理告警: rule_name={parsed_alert['rule_name']}, "
                    f"severity={parsed_alert['severity']}, "
                    f"is_recovered={parsed_alert['is_recovered']}"
                )

                # 判断是否需要语音告警
                if not self.should_trigger_voice_alert(parsed_alert):
                    logger.info(
                        f"跳过语音告警: severity={parsed_alert['severity']}, "
                        f"is_recovered={parsed_alert['is_recovered']} (仅一级告警触发语音)"
                    )
                    skipped_alerts += 1
                    results.append({
                        "rule_name": parsed_alert["rule_name"],
                        "severity": parsed_alert["severity"],
                        "action": "skipped",
                        "reason": "非一级告警或已恢复"
                    })
                    continue

                # 检查联系人配置
                contacts_for_alert = self._get_contacts_for_alert(alert, parsed_alert)
                if not contacts_for_alert:
                    logger.warning("没有配置告警联系人")
                    results.append({
                        "rule_name": parsed_alert["rule_name"],
                        "severity": parsed_alert["severity"],
                        "action": "failed",
                        "reason": "没有配置告警联系人"
                    })
                    continue

                # 发起电话告警
                for contact in contacts_for_alert:
                    try:
                        extended_fields = {
                            "server": parsed_alert["server"],
                            "level": parsed_alert["level_name"],
                            "time": parsed_alert["time"],
                            "name": contact.name
                        }

                        result = self.call_client.call(
                            mobile=contact.mobile,
                            cust_name=contact.name,
                            region=contact.region,
                            extended_fields=extended_fields
                        )

                        call_success = result.get("code") == 0
                        if call_success:
                            voice_alerts_sent += 1

                        results.append({
                            "rule_name": parsed_alert["rule_name"],
                            "severity": parsed_alert["severity"],
                            "contact": contact.name,
                            "mobile": contact.mobile,
                            "action": "voice_alert",
                            "success": call_success,
                            "response": result
                        })

                    except Exception as e:
                        logger.error(f"通知 {contact.name} 失败: {e}")
                        results.append({
                            "rule_name": parsed_alert["rule_name"],
                            "severity": parsed_alert["severity"],
                            "contact": contact.name,
                            "mobile": contact.mobile,
                            "action": "voice_alert",
                            "success": False,
                            "error": str(e)
                        })

            except Exception as e:
                logger.exception(f"处理告警失败: {e}")
                results.append({
                    "rule_name": alert.get("rule_name", "unknown"),
                    "action": "error",
                    "error": str(e)
                })

        return {
            "success": True,
            "message": f"处理完成: {voice_alerts_sent} 条语音告警发送, {skipped_alerts} 条跳过",
            "total_alerts": len(alerts),
            "voice_alerts_sent": voice_alerts_sent,
            "skipped_alerts": skipped_alerts,
            "results": results
        }


# ============================================================
# Flask 应用
# ============================================================

def create_app():
    """创建 Flask 应用"""
    app = Flask(__name__)

    # 初始化客户端
    call_client = OutboundCallClient()
    handler = N9EWebhookHandler(call_client)

    @app.route("/webhook/n9e", methods=["POST"])
    def n9e_webhook():
        """
        夜莺告警 Webhook 接口
        
        在夜莺告警规则中配置回调地址:
        http://<service-name>.<namespace>.svc.cluster.local:8080/webhook/n9e
        
        或者如果使用 Ingress:
        https://<your-domain>/webhook/n9e
        """
        try:
            webhook_data = request.get_json()
            
            if webhook_data is None:
                logger.warning("收到空的请求体")
                return jsonify({
                    "success": False,
                    "message": "请求体为空"
                }), 400

            logger.debug(f"收到 Webhook 数据: {json.dumps(webhook_data, ensure_ascii=False)}")
            
            result = handler.handle_webhook(webhook_data)
            return jsonify(result), 200

        except json.JSONDecodeError as e:
            logger.error(f"JSON 解析失败: {e}")
            return jsonify({
                "success": False,
                "message": f"JSON 解析失败: {str(e)}"
            }), 400

        except Exception as e:
            logger.exception("处理告警失败")
            return jsonify({
                "success": False,
                "message": str(e)
            }), 500

    @app.route("/health", methods=["GET"])
    def health_check():
        """健康检查接口"""
        return jsonify({
            "status": "healthy",
            "service": "n9e-alert-webhook",
            "timestamp": datetime.now().isoformat()
        }), 200

    @app.route("/ready", methods=["GET"])
    def readiness_check():
        """就绪检查接口"""
        # 检查 API Key 是否配置
        api_key = os.getenv("OUTBOUND_CALL_API_KEY")
        if not api_key:
            return jsonify({
                "status": "not_ready",
                "reason": "OUTBOUND_CALL_API_KEY not configured"
            }), 503

        return jsonify({
            "status": "ready",
            "service": "n9e-alert-webhook"
        }), 200

    @app.route("/", methods=["GET"])
    def index():
        """根路径 - 服务信息"""
        return jsonify({
            "service": "n9e-alert-webhook",
            "version": "1.0.0",
            "description": "夜莺(N9E)监控告警语音回调服务",
            "endpoints": {
                "webhook": "/webhook/n9e",
                "health": "/health",
                "ready": "/ready"
            }
        }), 200

    return app


# 创建应用实例 (供 gunicorn 使用)
app = create_app()


if __name__ == "__main__":
    import sys

    if len(sys.argv) > 1 and sys.argv[1] == "serve":
        # 启动 Flask 服务
        port = int(os.getenv("PORT", "8080"))
        debug = os.getenv("DEBUG", "false").lower() == "true"
        app.run(host="0.0.0.0", port=port, debug=debug)
    else:
        # 测试告警处理
        print("=" * 60)
        print("夜莺(N9E) Webhook 告警处理器 - 测试模式")
        print("=" * 60)
        
        # 模拟一级告警
        test_alerts = [
            {
                "id": 1,
                "rule_id": 100,
                "rule_name": "数据库CPU使用率过高",
                "rule_note": "Aurora数据库CPU超过阈值",
                "severity": 1,  # 一级告警
                "target_ident": "aurora-backend-index",
                "trigger_time": int(datetime.now().timestamp()),
                "trigger_value": "95.5",
                "is_recovered": False,
                "tags": {
                    "instance": "aurora-backend-index.cluster-xxx.ap-northeast-1.rds.amazonaws.com",
                    "region": "ap-northeast-1"
                },
                "annotations": {
                    "summary": "数据库实例 aurora-backend-index CPU使用率 95.5%"
                }
            },
            {
                "id": 2,
                "rule_id": 101,
                "rule_name": "内存使用率告警",
                "severity": 2,  # 二级告警 - 应该被跳过
                "target_ident": "web-server-01",
                "trigger_time": int(datetime.now().timestamp()),
                "trigger_value": "85.2",
                "is_recovered": False,
                "tags": {},
                "annotations": {}
            }
        ]

        print("\n测试数据:")
        print(json.dumps(test_alerts, ensure_ascii=False, indent=2))

        # 仅解析，不实际调用 API
        handler = N9EWebhookHandler(call_client=None, contacts=[
            AlertContact(name="测试用户", mobile="13800138000")
        ])
        
        print("\n解析结果:")
        for alert in test_alerts:
            parsed = handler.parse_alert(alert)
            should_voice = handler.should_trigger_voice_alert(parsed)
            print(f"\n规则: {parsed['rule_name']}")
            print(f"  级别: {parsed['severity']} ({parsed['level_name']})")
            print(f"  目标: {parsed['target_ident']}")
            print(f"  是否触发语音: {'是' if should_voice else '否'}")
            print(f"  服务器描述: {parsed['server']}")
            print(f"  时间: {parsed['time']}")
