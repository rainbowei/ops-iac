# Dify SQL Exporter

基于 [sql_exporter](https://github.com/burningalchemist/sql_exporter) 的 Prometheus 指标导出器，用于将 Dify PostgreSQL 数据库的 SQL 查询结果暴露为 Prometheus 指标，配合夜莺 (n9e) 实现统一告警管理。

## 架构总览

```
┌──────────────────┐     SQL 查询      ┌──────────────────┐
│   PostgreSQL     │◄──────────────────│   sql_exporter   │
│   (Dify DB)      │                   │  (K8s Pod:9399)  │
└──────────────────┘                   └────────┬─────────┘
                                                │ /metrics
                                                ▼
                                       ┌──────────────────┐
                                       │   Prometheus     │
                                       │   (K8s, 抓取)    │
                                       └────────┬─────────┘
                                                │ 数据源
                                                ▼
                                       ┌──────────────────┐
                                       │    夜莺 (n9e)     │
                                       │   配置告警规则    │
                                       └────────┬─────────┘
                                                │ 触发告警
                                                ▼
                                       ┌──────────────────┐
                                       │  飞书/语音/邮件   │
                                       └──────────────────┘
```

## 暴露的 Prometheus 指标

| 指标名 | 类型 | Labels | 说明 |
|--------|------|--------|------|
| `dify_workflow_fail_count` | Gauge | `app_id` | 最近 10 分钟内失败的 workflow 次数 |
| `dify_workflow_last_fail_timestamp` | Gauge | `app_id` | 最近一次失败的 Unix 时间戳 |
| `dify_workflow_status_total` | Gauge | `app_id`, `status` | 各状态的 workflow 计数 (成功/失败/运行中等) |

**指标输出示例：**

```
# HELP dify_workflow_fail_count Number of failed workflow runs in the recent 10 minutes
# TYPE dify_workflow_fail_count gauge
dify_workflow_fail_count{app_id="b0768f29-6083-4b81-94f5-e775098ab079"} 5

# HELP dify_workflow_last_fail_timestamp Unix timestamp of the most recent failed workflow run
# TYPE dify_workflow_last_fail_timestamp gauge
dify_workflow_last_fail_timestamp{app_id="b0768f29-6083-4b81-94f5-e775098ab079"} 1719849600

# HELP dify_workflow_status_total Count of workflow runs by status in the recent 10 minutes
# TYPE dify_workflow_status_total gauge
dify_workflow_status_total{app_id="b0768f29-6083-4b81-94f5-e775098ab079",status="failed"} 5
dify_workflow_status_total{app_id="b0768f29-6083-4b81-94f5-e775098ab079",status="succeeded"} 120
```

## 文件结构

```
dify-sql-exporter/
├── README.md                              # 本文件
└── deploy/
    └── kubernetes/
        └── deployment.yaml                # K8s 部署清单 (all-in-one)
            ├── Secret                     # PostgreSQL DSN 连接串
            ├── ConfigMap                  # sql_exporter 配置 + SQL 查询
            ├── Deployment                 # sql_exporter Pod
            ├── Service                    # ClusterIP Service (端口 9399)
            └── ServiceMonitor (可选)      # Prometheus Operator 自动发现
```

## 部署步骤

### 1. 修改数据库连接信息

编辑 `deploy/kubernetes/deployment.yaml` 中的 **Secret** 部分：

```yaml
stringData:
  # 格式: postgresql://用户名:密码@主机:端口/数据库名?sslmode=disable
  dsn: "postgresql://dify:你的实际密码@数据库地址:5432/dify?sslmode=disable"
```

**DSN 格式说明：**

| 数据库 | DSN 格式 |
|--------|----------|
| PostgreSQL | `postgresql://user:pass@host:5432/dbname?sslmode=disable` |
| MySQL | `mysql://user:pass@tcp(host:3306)/dbname` |

### 2. 调整 SQL 查询（按需）

如果需要修改查询的时间窗口、过滤条件等，编辑 ConfigMap 中 `dify_workflow.collector.yml` 对应的 SQL 语句。

例如将查询窗口从 10 分钟改为 5 分钟：

```sql
AND created_at > NOW() - INTERVAL '5 minutes'
```

### 3. 部署到 Kubernetes

```bash
# 部署
kubectl apply -f deploy/kubernetes/deployment.yaml

# 验证 Pod 状态
kubectl get pods -n n9e -l app=dify-sql-exporter

# 查看日志
kubectl logs -n n9e -l app=dify-sql-exporter -f
```

### 4. 验证指标采集

```bash
# 方式一：port-forward 本地验证
kubectl port-forward -n n9e svc/dify-sql-exporter 9399:9399
curl -s http://localhost:9399/metrics | grep dify_workflow

# 方式二：在集群内 Pod 中验证
kubectl run -it --rm curl-test --image=curlimages/curl -- \
  curl -s http://dify-sql-exporter.n9e.svc.cluster.local:9399/metrics | grep dify_workflow
```

### 5. 确认 Prometheus 抓取

Pod 已配置以下 annotations，支持 Prometheus 自动发现：

```yaml
annotations:
  prometheus.io/scrape: "true"
  prometheus.io/port: "9399"
  prometheus.io/path: "/metrics"
```

**如果使用 Prometheus Operator**，取消 `deployment.yaml` 末尾 `ServiceMonitor` 的注释，并确保 `release` label 匹配你的 Prometheus 实例的 `serviceMonitorSelector`。

可以在 Prometheus UI 的 `Status > Targets` 页面确认 `dify-sql-exporter` 已出现在 targets 列表中。

## n9e 告警规则配置

### 步骤

1. 登录夜莺 (n9e) 控制台
2. 进入 **告警管理 → 告警规则 → 新建规则**
3. 数据源选择 **Prometheus**
4. 填写 PromQL 表达式（见下方示例）
5. 配置告警级别、通知渠道等

### PromQL 告警规则示例

**规则 1：指定 App 失败次数告警**

```promql
# 当 app_id 为指定值的 workflow 在 10 分钟内失败次数 >= 3 时告警
dify_workflow_fail_count{app_id="b0768f29-6083-4b81-94f5-e775098ab079"} >= 3
```

**规则 2：所有 App 失败次数告警**

```promql
# 任意 app 在 10 分钟内失败次数 >= 3 时告警
dify_workflow_fail_count >= 3
```

**规则 3：失败率告警（结合状态统计）**

```promql
# 失败率超过 10% 时告警
dify_workflow_status_total{status="failed"}
/
ignoring(status) group_left
sum without(status) (dify_workflow_status_total)
> 0.1
```

**规则 4：长时间无成功运行**

```promql
# 超过 30 分钟没有成功的 workflow 运行时告警
time() - dify_workflow_last_fail_timestamp > 1800
```

### n9e 告警规则参考配置

| 配置项 | 推荐值 |
|--------|--------|
| 执行频率 | 60s |
| 持续时长 | 0s（立即触发）或 120s（持续 2 分钟再触发） |
| 告警级别 | 二级告警 (Warning)，可根据业务重要性调整 |
| 通知渠道 | 飞书 Webhook / 邮件 / 语音（一级告警） |
| 恢复通知 | 建议开启 |

## 与原 Shell 脚本对比

| 对比项 | Shell 脚本 (crontab) | sql_exporter + n9e |
|--------|---------------------|-------------------|
| 执行方式 | crontab 定时执行 | Prometheus 定时抓取 (60s) |
| 告警渠道 | 仅 Lark Webhook | n9e 统一管理 (飞书/语音/邮件/钉钉) |
| 历史数据 | 无 | Prometheus 存储，Grafana 可视化 |
| 运维管理 | 分散在各机器，维护成本高 | K8s 统一管理，声明式部署 |
| 告警抑制/静默 | 无 | n9e 原生支持 |
| 告警升级 | 无 | n9e 支持多级告警升级 |
| 多实例支持 | 需要复制脚本 | 一条 SQL 自动按 app_id 分组 |
| 高可用 | 单点 | K8s 自动重启 |

## 自定义扩展

### 新增监控查询

编辑 ConfigMap 中的 `dify_workflow.collector.yml`，添加新的 metric 块：

```yaml
- metric_name: dify_workflow_avg_duration
  type: gauge
  help: "Average workflow execution duration in seconds"
  key_labels:
    - app_id
  values:
    - avg_duration
  query: |
    SELECT
      app_id,
      AVG(EXTRACT(EPOCH FROM (updated_at - created_at))) AS avg_duration
    FROM workflow_runs
    WHERE created_at > NOW() - INTERVAL '30 minutes'
    GROUP BY app_id
```

修改后重新 apply 即可：

```bash
kubectl apply -f deploy/kubernetes/deployment.yaml
# sql_exporter 会自动重新加载配置（或等 Pod 滚动更新）
```

### 监控 MySQL 数据库

如果需要监控 MySQL 数据库，只需：

1. 将 Secret 中的 DSN 改为 MySQL 格式：
   ```
   mysql://user:pass@tcp(host:3306)/dbname
   ```

2. 将 SQL 查询中 PostgreSQL 特有语法替换为 MySQL 语法：
   ```sql
   -- PostgreSQL: NOW() - INTERVAL '10 minutes'
   -- MySQL:      DATE_SUB(NOW(), INTERVAL 10 MINUTE)

   -- PostgreSQL: EXTRACT(EPOCH FROM ...)::bigint
   -- MySQL:      UNIX_TIMESTAMP(...)
   ```

## 故障排查

```bash
# 1. 查看 Pod 状态和事件
kubectl describe pod -n n9e -l app=dify-sql-exporter

# 2. 查看 sql_exporter 日志
kubectl logs -n n9e -l app=dify-sql-exporter -f

# 3. 测试数据库连通性
kubectl run -it --rm pg-test --image=postgres:15 -- \
  psql "postgresql://dify:password@db-host:5432/dify" -c "SELECT 1"

# 4. 手动检查 metrics 端点
kubectl port-forward -n n9e svc/dify-sql-exporter 9399:9399
curl -s http://localhost:9399/metrics

# 5. 在 Prometheus 中查询
# 访问 Prometheus UI → Status → Targets，确认 dify-sql-exporter 状态为 UP
# 访问 Prometheus UI → Graph，输入 dify_workflow_fail_count 查看数据
```

## 参考链接

- [sql_exporter GitHub](https://github.com/burningalchemist/sql_exporter)
- [sql_exporter 配置文档](https://github.com/burningalchemist/sql_exporter/blob/master/documentation/sql_exporter.yml)
- [夜莺 (n9e) 官方文档](https://flashcat.cloud/docs/)
- [PromQL 查询语法](https://prometheus.io/docs/prometheus/latest/querying/basics/)
