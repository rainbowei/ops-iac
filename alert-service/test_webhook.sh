#!/bin/bash
# ============================================================
# 夜莺(N9E) 告警 Webhook 测试脚本
# ============================================================

# 默认配置
WEBHOOK_URL="${WEBHOOK_URL:-http://localhost:8080/webhook/n9e}"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "============================================================"
echo "夜莺(N9E) 告警 Webhook 测试脚本"
echo "============================================================"
echo ""
echo "Webhook URL: ${WEBHOOK_URL}"
echo ""

# 测试1: 健康检查
echo -e "${YELLOW}[测试1] 健康检查${NC}"
HEALTH_RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" "${WEBHOOK_URL%/webhook/n9e}/health" 2>/dev/null)
if [ "$HEALTH_RESPONSE" == "200" ]; then
    echo -e "${GREEN}✓ 健康检查通过${NC}"
else
    echo -e "${RED}✗ 健康检查失败 (HTTP ${HEALTH_RESPONSE})${NC}"
    echo -e "${YELLOW}请确保服务已启动: python n9e_webhook_handler.py serve${NC}"
    exit 1
fi
echo ""

# 测试2: 一级告警 (应触发语音告警)
echo -e "${YELLOW}[测试2] 一级告警 (severity=1) - 应触发语音告警${NC}"
CRITICAL_ALERT='[{
    "id": 1,
    "rule_id": 100,
    "rule_name": "数据库CPU使用率过高",
    "rule_note": "Aurora数据库CPU超过阈值",
    "severity": 1,
    "target_ident": "aurora-backend-index",
    "trigger_time": '$(date +%s)',
    "trigger_value": "95.5",
    "is_recovered": false,
    "tags": {
        "instance": "aurora-backend-index.cluster-xxx.ap-northeast-1.rds.amazonaws.com",
        "region": "ap-northeast-1"
    },
    "annotations": {
        "summary": "数据库实例 aurora-backend-index CPU使用率 95.5%"
    }
}]'

echo "发送请求..."
RESPONSE=$(curl -s -X POST "${WEBHOOK_URL}" \
    -H "Content-Type: application/json" \
    -d "${CRITICAL_ALERT}")

echo "响应:"
echo "${RESPONSE}" | python3 -m json.tool 2>/dev/null || echo "${RESPONSE}"
echo ""

# 测试3: 二级告警 (应跳过语音告警)
echo -e "${YELLOW}[测试3] 二级告警 (severity=2) - 应跳过语音告警${NC}"
WARNING_ALERT='[{
    "id": 2,
    "rule_id": 101,
    "rule_name": "内存使用率告警",
    "rule_note": "内存使用率超过80%",
    "severity": 2,
    "target_ident": "web-server-01",
    "trigger_time": '$(date +%s)',
    "trigger_value": "85.2",
    "is_recovered": false,
    "tags": {},
    "annotations": {}
}]'

echo "发送请求..."
RESPONSE=$(curl -s -X POST "${WEBHOOK_URL}" \
    -H "Content-Type: application/json" \
    -d "${WARNING_ALERT}")

echo "响应:"
echo "${RESPONSE}" | python3 -m json.tool 2>/dev/null || echo "${RESPONSE}"
echo ""

# 测试4: 告警恢复 (应跳过语音告警)
echo -e "${YELLOW}[测试4] 一级告警恢复 (is_recovered=true) - 应跳过语音告警${NC}"
RECOVERED_ALERT='[{
    "id": 3,
    "rule_id": 100,
    "rule_name": "数据库CPU使用率过高",
    "severity": 1,
    "target_ident": "aurora-backend-index",
    "trigger_time": '$(date +%s)',
    "trigger_value": "45.2",
    "is_recovered": true,
    "tags": {},
    "annotations": {}
}]'

echo "发送请求..."
RESPONSE=$(curl -s -X POST "${WEBHOOK_URL}" \
    -H "Content-Type: application/json" \
    -d "${RECOVERED_ALERT}")

echo "响应:"
echo "${RESPONSE}" | python3 -m json.tool 2>/dev/null || echo "${RESPONSE}"
echo ""

# 测试5: 多条告警 (混合级别)
echo -e "${YELLOW}[测试5] 多条告警 (混合级别)${NC}"
MIXED_ALERTS='[
    {
        "id": 4,
        "rule_id": 102,
        "rule_name": "K8s Pod OOMKilled",
        "severity": 1,
        "target_ident": "backend-api-pod-xxx",
        "trigger_time": '$(date +%s)',
        "trigger_value": "1",
        "is_recovered": false,
        "annotations": {
            "summary": "Pod 因内存不足被杀死"
        }
    },
    {
        "id": 5,
        "rule_id": 103,
        "rule_name": "磁盘使用率告警",
        "severity": 3,
        "target_ident": "log-server-01",
        "trigger_time": '$(date +%s)',
        "trigger_value": "75",
        "is_recovered": false
    }
]'

echo "发送请求..."
RESPONSE=$(curl -s -X POST "${WEBHOOK_URL}" \
    -H "Content-Type: application/json" \
    -d "${MIXED_ALERTS}")

echo "响应:"
echo "${RESPONSE}" | python3 -m json.tool 2>/dev/null || echo "${RESPONSE}"
echo ""

echo "============================================================"
echo -e "${GREEN}测试完成${NC}"
echo "============================================================"
echo ""
echo "说明:"
echo "  - 一级告警 (severity=1): 触发语音告警"
echo "  - 二级告警 (severity=2): 跳过语音告警"
echo "  - 三级告警 (severity=3): 跳过语音告警"
echo "  - 告警恢复 (is_recovered=true): 跳过语音告警"
echo ""
echo "夜莺告警规则配置回调地址:"
echo "  集群内部: http://n9e-alert-webhook.n9e.svc.cluster.local:8080/webhook/n9e"
echo ""
