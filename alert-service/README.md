# 夜莺(N9E) 告警语音回调服务

用于接收夜莺(N9E)监控系统的告警回调，当告警等级为**一级告警**时，自动触发语音告警通知。

## 功能特性

- ✅ 接收夜莺 Webhook 告警回调
- ✅ 仅一级告警（severity=1）触发语音告警
- ✅ 二级、三级告警自动跳过
- ✅ 告警恢复通知自动跳过
- ✅ 支持多联系人配置
- ✅ 支持 Kubernetes 部署

## 快速开始

### 1. 本地测试

```bash
# 安装依赖
pip install -r requirements.txt

# 设置环境变量
export OUTBOUND_CALL_API_KEY="your_api_key_here"
export ALERT_CONTACTS="张三:13800138001:cn,李四:13800138002:cn"

# 启动服务
python n9e_webhook_handler.py serve

# 另一个终端运行测试
chmod +x test_webhook.sh
./test_webhook.sh
```

### 2. Docker 构建

```bash
# 构建镜像
docker build -t n9e-alert-webhook:latest .

# 运行容器
docker run -d \
  -p 8080:8080 \
  -e OUTBOUND_CALL_API_KEY="your_api_key_here" \
  -e ALERT_CONTACTS="张三:13800138001:cn,李四:13800138002:cn" \
  --name n9e-alert-webhook \
  n9e-alert-webhook:latest
```

### 3. Kubernetes 部署

```bash
# 1. 修改配置
vim deploy/kubernetes/deployment.yaml
# - 修改 Secret 中的 API Key
# - 修改 ConfigMap 中的联系人
# - 修改镜像地址

# 2. 部署到 n9e 命名空间
kubectl apply -f deploy/kubernetes/deployment.yaml

# 3. 验证部署
kubectl get pods -n n9e -l app=n9e-alert-webhook
kubectl logs -n n9e -l app=n9e-alert-webhook
```

## 夜莺配置

在夜莺告警规则中配置回调地址：

```
http://n9e-alert-webhook.n9e.svc.cluster.local:8080/webhook/n9e
```

## API 接口

| 接口 | 方法 | 说明 |
|------|------|------|
| `/webhook/n9e` | POST | 接收夜莺告警回调 |
| `/health` | GET | 健康检查 |
| `/ready` | GET | 就绪检查 |
| `/` | GET | 服务信息 |

## 环境变量

| 变量名 | 说明 | 默认值 |
|--------|------|--------|
| `OUTBOUND_CALL_API_URL` | 语音告警 API 地址 | `https://out-call.sosovalue.io/api/v1/outbound-call` |
| `OUTBOUND_CALL_API_KEY` | 语音告警 API Key | 必填 |
| `ALERT_CONTACTS` | 告警联系人 | `姓名:手机号:区域,...` |
| `VOICE_ALERT_MAX_SEVERITY` | 触发语音的最高级别 | `1` (仅一级告警) |
| `LOG_LEVEL` | 日志级别 | `INFO` |

## 告警级别说明

| 级别 | severity | 说明 | 是否语音告警 |
|------|----------|------|--------------|
| 一级告警 | 1 | 灾难级别 | ✅ 触发 |
| 二级告警 | 2 | 警告级别 | ❌ 跳过 |
| 三级告警 | 3 | 信息级别 | ❌ 跳过 |
| 告警恢复 | - | is_recovered=true | ❌ 跳过 |

## 夜莺 Webhook 数据格式

```json
[
  {
    "id": 123,
    "rule_id": 100,
    "rule_name": "CPU使用率过高",
    "rule_note": "告警说明",
    "severity": 1,
    "target_ident": "server-01",
    "trigger_time": 1640000000,
    "trigger_value": "95.5",
    "is_recovered": false,
    "tags": {
      "instance": "10.0.0.1:9090"
    },
    "annotations": {
      "summary": "CPU 使用率 95.5%"
    }
  }
]
```

## 语音告警 API 请求格式

```json
{
  "mobile": "13800138001",
  "custName": "张三",
  "region": "cn",
  "extendedFields": {
    "server": "server-01: CPU使用率过高 (当前值: 95.5)",
    "level": "灾难",
    "time": "2025-01-14 10:45:00",
    "name": "张三"
  }
}
```

## 阿里云云监控（函数计算 FC）使用方式

本仓库提供了一个“纯函数入口”的云监控处理器：`aliyun_cloudmonitor_fc.py`，用于在阿里云云监控告警规则里选择“函数计算 FC”动作时直接调用。

### 调试：抓取云监控实际传入的数据（推荐先做一次）

如果你不确定云监控到底传了哪些字段、是否有 `body` 包裹、是否 base64，可先用调试函数把 event 原样回显出来：

- **文件**：`alert-service/aliyun_fc_debug_handler.py`
- **请求处理程序类型**：处理事件请求
- **Handler**：`aliyun_fc_debug_handler.handler`

触发一次云监控动作后，在 FC 的函数日志/调用结果里查看返回字段：
- `raw_event`：原始 event（如果是 dict）
- `parsed_body` / `raw_body_text`：如果 event 里有 body，会把 body 解出来（含 base64）

### 入口函数

- **入口（Handler）填写规则**：按“代码包内的 Python 模块名.函数名”，不是仓库路径。
- **如果你把 `aliyun_cloudmonitor_fc.py` 放在代码包根目录上传**：入口填 `aliyun_cloudmonitor_fc.handler`
- **如果你把文件改名为 `index.py`（常见做法）并放在代码包根目录上传**：入口填 `index.handler`

### 必要环境变量

- `OUTBOUND_CALL_API_KEY`: 外呼 API Key（必填）
- `OUTBOUND_CALL_API_URL`: 外呼 API 地址（可选，默认 `https://out-call.sosovalue.io/api/v1/outbound-call`）
- `VOICE_ALERT_MAX_SEVERITY`: 触发语音的最高级别（默认 `1`，即仅 CRITICAL）
- `LOG_LEVEL`: `INFO`/`DEBUG`

### 联系人分组（按 product 路由）

代码支持按云监控事件里的 `product` 字段，把电话通知路由到不同分组的联系人：

- **soso-middleware**：`polardb,KVstore,MongoDB,RDS,RocketMQ`
- **soso-bigdata**：`flink,EMR`
- **soso-other**：其他所有 product

可用环境变量覆盖产品列表：
- `SOSO_MIDDLEWARE_PRODUCTS="polardb,KVstore,MongoDB,RDS,RocketMQ"`
- `SOSO_BIGDATA_PRODUCTS="flink,EMR"`

每个分组的联系人用同一种格式配置：

- **电话联系人**：`姓名:手机号:区域,...`
- **电话 + Lark @（可选第 4 段）**：`姓名:手机号:区域:lark_user_id,...`
  - `lark_user_id` 通常是 Lark 的 `open_id/user_id`（形如 `ou_xxx`）

- `ALICLOUD_ALERT_CONTACTS_MIDDLEWARE`: middleware 组联系人（例如 `samson:138...:cn,vincent:138...:cn`）
- `ALICLOUD_ALERT_CONTACTS_BIGDATA`: bigdata 组联系人
- `ALICLOUD_ALERT_CONTACTS_OTHER`: other 组联系人

兼容旧配置（作为兜底）：如果对应分组没配，会回退读取：
- `ALICLOUD_ALERT_CONTACTS` 或 `ALERT_CONTACTS`

- `LOG_LEVEL`: `INFO`/`DEBUG`

### Lark 群机器人告警（可选）

如果你希望在飞书/Lark 群里告警并按分组 `@` 对应人员：

- 配置机器人 Webhook：
  - `LARK_WEBHOOK_URL="https://open.larksuite.com/open-apis/bot/v2/hook/xxxx"`
- 在联系人配置里给对应人员追加第 4 段 `lark_user_id`，例如：
  - `ALICLOUD_ALERT_CONTACTS_MIDDLEWARE="samson:1827...:cn:ou_xxx,vincent:1860...:cn:ou_yyy"`

默认行为：只在“会触发语音”的告警时发送 Lark 卡片；如需所有级别都发：
- `LARK_NOTIFY_ON_ALL_LEVELS=true`

#### Lark 卡片“同类告警合并/去重”（推荐开启，防刷屏）

云监控在同一时刻可能对同一规则按不同 `podName`/节点维度同时触发，导致群里短时间刷出很多张卡片。`aliyun_cloudmonitor_fc.py` 支持一个 **best-effort 的时间窗去重/合并统计**：

- **行为**：
  - 在一个时间窗内（例如 120 秒），同一“规则 + 指标 + 集群维度”的告警会被聚合折叠：**默认只发很少的卡片（避免爆屏）**
  - 首条告警可选 **短暂缓冲**（例如 2 秒）：等待同一波不同实例的同类告警写入聚合缓存后，再发出第一张卡片（卡片里会展示“累计次数/涉及实例”）
  - 时间窗内后续同类告警会继续累计（次数 + 实例列表），默认不再逐条发送
  - 如需“窗口内持续更新汇总”（例如每 60 秒发一次汇总卡片），可开启 **周期性重发汇总卡片**（仍然远少于逐条刷屏）
- **注意**：该能力默认把状态写在 FC 的 `/tmp` 文件里，属于 best-effort（冷启动/扩容实例时状态会丢），但能显著减少爆屏。

环境变量：
- `LARK_DEDUP_WINDOW_SECONDS`: Lark 卡片去重时间窗（秒）。`0` 表示关闭（默认）
  - 示例：`LARK_DEDUP_WINDOW_SECONDS=120`
- `LARK_DEDUP_TTL_SECONDS`: 去重缓存保留时间（秒），用于自动清理老记录（默认 `86400`）
- `LARK_DEDUP_STORE_PATH`: 去重缓存文件路径（默认 `/tmp/aliyun_cloudmonitor_lark_dedup.json`）
- `LARK_DEDUP_INITIAL_DELAY_SECONDS`: 首条告警缓冲时间（秒）。用于“同一时间点”更像一次合并（默认 `0`，不缓冲；建议 `1~3`）
- `LARK_DEDUP_RESEND_SECONDS`: 窗口内周期性重发汇总卡片间隔（秒）。`0` 表示关闭（默认）
- `LARK_DEDUP_RESEND_MIN_INCREMENT`: 触发一次“汇总重发”所需的最小增量（默认 `1`，建议 `3~10`，避免太频繁）
- `LARK_DEDUP_DIM_KEYS`: 指纹里使用的“集群/资源维度”白名单（CSV）。为空则使用内置默认维度集合
- `LARK_DEDUP_IGNORE_DIM_KEYS`: 指纹里忽略的维度黑名单（CSV），默认 `podName,nodeId`（用于把“同集群不同 Pod/节点”合并掉）

#### 更推荐的“真正聚合”方案（强一致、可折叠/汇总）

如果你希望做到**指定时间窗内真正合并**（例如 1 分钟汇总成 1 张卡片、可展开查看 Pod 列表），推荐把“收事件”和“发通知”解耦：

- **方案 A（推荐）**：云监控 -> EventBridge/MNS/Kafka -> 聚合服务（Redis/表格存储） -> 定时 flush（每 30~60 秒） -> Lark
  - 聚合服务按 fingerprint（集群+规则+指标）聚合，把 podName 列表/计数做成一张汇总卡片
  - 还可以加“只保留 TopN pod + 总数”的折叠展示，体验最好
- **方案 B（简单）**：云监控 -> Log Service -> 定时任务查询过去 N 秒的同类告警 -> 发汇总卡片

当前仓库内的 FC 版本更偏轻量；如果你需要上述“强聚合”，我也可以基于你们现有的基础设施（是否有 Redis/MNS/事件总线）给一个落地实现。


## 目录结构

```
alert-service/
├── n9e_webhook_handler.py   # 主程序
├── config.py                 # 配置文件
├── requirements.txt          # Python 依赖
├── Dockerfile                # Docker 镜像
├── test_webhook.sh           # 测试脚本
├── README.md                 # 说明文档
└── deploy/
    └── kubernetes/
        └── deployment.yaml   # K8s 部署配置
```

## 故障排查

```bash
# 查看 Pod 状态
kubectl get pods -n n9e -l app=n9e-alert-webhook

# 查看日志
kubectl logs -n n9e -l app=n9e-alert-webhook -f

# 测试连通性
kubectl run -it --rm debug --image=curlimages/curl -n n9e -- \
  curl http://n9e-alert-webhook.n9e.svc.cluster.local:8080/health

# 手动测试告警
kubectl run -it --rm debug --image=curlimages/curl -n n9e -- \
  curl -X POST http://n9e-alert-webhook.n9e.svc.cluster.local:8080/webhook/n9e \
  -H "Content-Type: application/json" \
  -d '[{"rule_name":"测试","severity":1,"target_ident":"test","trigger_time":1234567890,"is_recovered":false}]'
```
