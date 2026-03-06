#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
夜莺(N9E)告警服务配置文件

配置方式优先级:
1. 环境变量
2. 配置文件
3. 默认值
"""

import os
from dataclasses import dataclass, field


@dataclass
class OutboundCallConfig:
    """电话告警 API 配置"""
    api_url: str = "https://out-call.sosovalue.io/api/v1/outbound-call"
    api_key: str = ""
    timeout: int = 30
    max_retries: int = 3

    @classmethod
    def from_env(cls) -> "OutboundCallConfig":
        return cls(
            api_url=os.getenv("OUTBOUND_CALL_API_URL", cls.api_url),
            api_key=os.getenv("OUTBOUND_CALL_API_KEY", ""),
            timeout=int(os.getenv("OUTBOUND_CALL_TIMEOUT", "30")),
            max_retries=int(os.getenv("OUTBOUND_CALL_MAX_RETRIES", "3"))
        )


@dataclass
class AlertContact:
    """告警联系人"""
    name: str
    mobile: str
    region: str = "cn"

    def to_dict(self) -> dict:
        return {
            "name": self.name,
            "mobile": self.mobile,
            "region": self.region
        }


@dataclass
class AlertConfig:
    """告警配置"""
    # 是否在告警恢复时发送语音通知 (默认不发送)
    notify_on_recovery: bool = False
    
    # 触发语音告警的最高级别 (1=一级告警, 2=二级, 3=三级)
    # 默认只有一级告警触发语音
    voice_alert_max_severity: int = 1

    # 告警联系人列表
    contacts: list[AlertContact] = field(default_factory=list)

    @classmethod
    def from_env(cls) -> "AlertConfig":
        """从环境变量加载配置"""
        # 从环境变量解析联系人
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

        return cls(
            notify_on_recovery=os.getenv("ALERT_NOTIFY_ON_RECOVERY", "false").lower() == "true",
            voice_alert_max_severity=int(os.getenv("VOICE_ALERT_MAX_SEVERITY", "1")),
            contacts=contacts
        )


# 默认配置实例
DEFAULT_OUTBOUND_CALL_CONFIG = OutboundCallConfig.from_env()
DEFAULT_ALERT_CONFIG = AlertConfig.from_env()


# ============================================================
# 夜莺(N9E)告警级别说明
# ============================================================
# 
# 夜莺告警级别 (severity):
#   1 = 一级告警 (Critical/灾难) - 需要立即处理
#   2 = 二级告警 (Warning/警告) - 需要关注
#   3 = 三级告警 (Info/信息) - 仅供参考
#
# 默认配置：只有一级告警触发语音告警
#
# 可以通过环境变量 VOICE_ALERT_MAX_SEVERITY 调整:
#   - 设置为 1: 只有一级告警触发语音
#   - 设置为 2: 一级和二级告警都触发语音
#   - 设置为 3: 所有级别都触发语音
#
# ============================================================


# ============================================================
# 生产环境联系人配置示例
# ============================================================

# 示例: 生产环境联系人
PRODUCTION_CONTACTS = [
    AlertContact(name="值班工程师A", mobile="13800138001", region="cn"),
    AlertContact(name="值班工程师B", mobile="13800138002", region="cn"),
    AlertContact(name="技术总监", mobile="13800138003", region="cn"),
]

# 按服务分组的联系人 (可选，用于更精细的告警路由)
SERVICE_CONTACTS = {
    "database": [
        AlertContact(name="DBA-A", mobile="13800138001", region="cn"),
        AlertContact(name="DBA-B", mobile="13800138002", region="cn"),
    ],
    "kubernetes": [
        AlertContact(name="SRE-A", mobile="13800138003", region="cn"),
        AlertContact(name="SRE-B", mobile="13800138004", region="cn"),
    ],
    "network": [
        AlertContact(name="网络工程师", mobile="13800138005", region="cn"),
    ]
}
