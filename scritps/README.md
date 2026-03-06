# scripts 说明与用法

本文档说明 `scritps/` 目录下两个常用“一键脚本”的用途与用法：

- `jumpserver_prod_ops_apne1.sh`：**基础设施 + Jumpserver**（不包含 Jenkins）
- `jenkins_prod_ops_apne1.sh`：**Jenkins**（创建/更新/重建/刷新 ALB target/可选 Route53）
- `bigdata_prod_soso_apne1.sh`：**prod-soso Bigdata**（创建/更新安全组 + bigdata 子网 EC2：ansible/hadoop/starrocks/dolphin 等）
- `bigdata_init_ansible_prod_soso_apne1.sh`：**初始化 + Ansible 控制机**（只创建 bigdata SG + ansible IAM profile + ansible EC2）
- `bigdata_aws_hosts_prod_soso_apne1.sh`：**创建 bigdata 主机（AWS）**（SG + Hadoop 5 台 + StarRocks 3 台；主机名以 aws- 开头）
- `crawler_prod_soso_apne1.sh`：**Crawler 节点生命周期管理**（master/worker 创建、重建、销毁）
- `vpc_peering_prod_ops_to_prod_soso_apne1.sh`：**prod-ops ↔ prod-soso VPC 打通**（VPC Peering + 双向路由 + DNS resolution）
- `network_prod_soso_apne1.sh`：**prod-soso 网络初始化**（backend 可选 + VPC + NAT + SG）
- `jumpserver_sync.py`：**集中式自动纳管**（从 AWS 拉取 EC2，按规则自动创建 Jumpserver 目录并注册资产）

> 说明：目录名是 `scritps/`（拼写如此），不是 `scripts/`。

## 通用前置条件

- 已安装：`aws`、`terraform`、`terragrunt`
- 已配置 AWS 凭证（脚本会执行 `aws sts get-caller-identity` 做校验）
- 在仓库根目录执行（或用绝对路径执行脚本也可以）
- 脚本内部会用 `(cd <模块目录> && TG_NON_INTERACTIVE=true terragrunt <cmd> ...)` 的方式执行，下面会把每一步对应的目录和命令展开写清楚

## 3) `jumpserver_sync.py`（集中式自动纳管 Jumpserver）

### 目标

在一台管理机（Terraform Server / Jenkins 主机）上执行一次脚本，即可：

- 从 AWS 查询 EC2（按区域、可选按 tag 过滤）
- 读取实例 tag 与子网 tag:Name
- 按你预定义的资产目录规则（`DEFAULT/ops/...`、`DEFAULT/soso/...`）**自动创建目录节点**
- 将主机资产 **自动创建/更新** 并挂到对应节点

### 适用场景

- 你觉得 EventBridge/Lambda 太重，只想“主机创建好后跑一次脚本”
- 需要全量补齐（历史主机补注册）或定时巡检（每天/每小时跑一次）

### 用法

> 注意：建议在 **Terraform Server** 上跑（已有 AWS 凭证与网络环境），也可以在 Jenkins Pipeline 里 SSH 到 Terraform Server 执行。

#### A) 最小运行示例（同步 ap-northeast-1）

```bash
export AWS_REGIONS="ap-northeast-1"
export JUMPSERVER_URL="http://jumpserver.ops.internal"   # 你们当前走 80
export JUMPSERVER_TOKEN="******"                         # Jumpserver Token / JWT（若你们启用 Token/Bearer 认证）
# export JMS_ROOT=""                                     # 默认是空：表示直接在组织根 DEFAULT 下创建 ops/soso（推荐）

python3 ./scritps/jumpserver_sync.py
```

#### D) 清理“已销毁主机”的遗留资产（删除缺失资产）

当 AWS 上某些 EC2 已经销毁，但 JumpServer 里资产还在时，可以用 **prune** 功能做对齐：

- **默认 dry-run（不删除，只打印将要删除的资产）**：

```bash
python3 ./scritps/jumpserver_sync.py --prune-missing
```

- **确认无误后真正删除**（危险操作，建议先 dry-run）：

```bash
python3 ./scritps/jumpserver_sync.py --prune-missing --prune-apply
```

- **使用单独的“删除脚本”入口（推荐）**：

```bash
./scritps/jumpserver_prune_missing.sh          # dry-run
./scritps/jumpserver_prune_missing.sh --apply  # real delete
```

说明：

- 清理范围默认限制在脚本管理的目录前缀（`/DEFAULT/ops/ops-01`、`/DEFAULT/ops/ops-02`、`/DEFAULT/soso/*`）。
- 你也可以额外指定清理范围（多次传 `--prefix`）：

```bash
./scritps/jumpserver_prune_missing.sh --apply --prefix "/DEFAULT/soso/bigdata"
```

#### A5) 同步后自动绑定 SSH 用户（ubuntu + 密钥）

如果你希望“同步到 JumpServer 的主机资产”自动绑定 SSH 系统用户（例如 `ubuntu`），你只需要提供私钥即可：

```bash
# 默认用户名就是 ubuntu；如需修改：
export JUMPSERVER_SSH_USERNAME="ubuntu"

# 二选一：推荐用文件路径（避免把私钥写进 shell history）
export JUMPSERVER_SSH_PRIVATE_KEY_FILE="/path/to/terraform-test.pem"

# 或者：直接写入私钥内容（不推荐）
# export JUMPSERVER_SSH_PRIVATE_KEY="$(cat /path/to/terraform-test.pem)"

python3 ./scritps/jumpserver_sync.py
```

说明：

- 脚本会先确保 JumpServer 里存在一个对应的 **System User**（username=`ubuntu`，SSH Key 认证）
- 然后对每台 upsert 成功的资产做一次“绑定系统用户”的 PATCH
- 如果你的 JumpServer v4 API 字段存在差异，脚本会自动做多端点/多字段 fallback；绑定失败只会输出 `[WARN]`，不会影响资产/目录同步

如果你看到类似报错：

- `SSH 系统用户初始化失败 ... list endpoint failed for all candidates`

说明你这套 JumpServer 的 **System User API 端点**可能不是常见的 `/api/v1/assets/system-users/`。你可以运行下面的 probe 来确认真实端点：

```bash
python3 ./scritps/jumpserver_sync.py --probe-system-user-api
```

你们如果是 JumpServer v4 且“绑定用户+密钥”走 **accounts 模块**（例如你提到的 `POST /api/v1/accounts/account-templates/`），请用下面的 probe 来确认端点是否可用：

```bash
python3 ./scritps/jumpserver_sync.py --probe-accounts-api
```

#### A4) 只同步单台主机（适合 Jenkins：创建完 EC2 后立刻纳管）

三选一即可（都会在 `AWS_REGIONS` 范围内搜索，找到后立即停止）：

```bash
# 1) 按 InstanceId
python3 ./scritps/jumpserver_sync.py --instance-id i-xxxxxxxxxxxxxxxxx

# 2) 按私网 IP
python3 ./scritps/jumpserver_sync.py --private-ip 172.20.4.10

# 3) 按 tag:Name
python3 ./scritps/jumpserver_sync.py --name-tag prod-soso-ai-tokenbar-01
```

#### A2) 如果你们 Jumpserver 返回 `WWW-Authenticate: Signature ...`（推荐使用 AccessKey/SecretKey）

有些 Jumpserver v4 环境默认要求 **HTTP Signature (AK/SK)**，此时 `Token xxx` 会一直 401。
请在 Jumpserver Web 里创建/查看 AccessKey/SecretKey（一般在“个人设置/访问密钥/AccessKey”），然后这样运行：

```bash
export AWS_REGIONS="ap-northeast-1"
export JUMPSERVER_URL="http://jumpserver.ops.internal"
export JUMPSERVER_ACCESS_KEY="你的AccessKey"
export JUMPSERVER_SECRET_KEY="你的SecretKey"

python3 ./scritps/jumpserver_sync.py
```

#### A3) 平台字段（platform）说明

JumpServer v4 创建 Host 资产时，`platform` 有时需要 **平台ID(UUID)** 而不是字符串 `"Linux"`。
脚本会默认用 `JUMPSERVER_PLATFORM_NAME=Linux` 并自动去 `/api/v1/assets/platforms/` 查询并转换成 ID。

你也可以显式指定平台名：

```bash
export JUMPSERVER_PLATFORM_NAME="Linux"
```

#### B) 只同步生产环境（按 tag:environment=prod 过滤）

你的仓库 `shared-infa/terraform/env.hcl` 默认 `environment=prod`，如果你也把它打到了 EC2 tag 上（tag key = `environment`），可以这样过滤：

```bash
export TAG_ENV="prod"
python3 ./scritps/jumpserver_sync.py
```

#### B2) 只纳管到指定目录（例如只纳管 ops/ops-01）

（已移除：ONLY_PATH_PREFIXES / 强制重建资产等高级开关，脚本仅保留核心同步与 probe 排障能力）

#### C) 包含非 running 的实例

```bash
export ONLY_RUNNING="false"
python3 ./scritps/jumpserver_sync.py
```

### 目录规则说明（与你的需求对齐）

脚本内置规则（可按你实际子网 tag:Name 调整）：

- `private-devops01` → `ops/ops-01/`（在组织根 DEFAULT 下）
- `private-devops02` → `ops/ops-02/`（在组织根 DEFAULT 下）
- `private-backend` → `soso/backend/`（在组织根 DEFAULT 下）
- `private-bigdata` → `soso/bigdata/`（在组织根 DEFAULT 下）
- `private-shared` → `soso/shared/`（在组织根 DEFAULT 下）

细分类：

- **ops**：默认不按 `tag:Service` 分层（主机直接挂在 `ops/ops-01` 或 `ops/ops-02` 下）；安全类主机会落到 `ops/ops-01/security/`
- **soso**：取实例 `tag:Service` 作为下一层目录（例如 `crawler`）；对 `crawler` 再取 `tag:Role` 作为子目录（例如 `master` / `worker`）

### 推荐：用 EC2 Tag 固化 Jumpserver 目录（更稳定）

为了避免依赖子网名称解析或 Jumpserver 节点搜索行为，建议给 EC2 打下面 2 个 Tag：

- `jp-dir`: 根目录（例如 `ops` / `soso`）
- `jp-subdir`: 二级目录（例如 `ops-01` / `ops-02` / `backend` / `bigdata` / `shared`）

脚本会优先使用 `jp-dir + jp-subdir` 来决定目录。

### 所需权限（管理机侧）

- AWS：需要 `ec2:DescribeInstances`、`ec2:DescribeSubnets`（用 aws cli 时通常已有）
- Jumpserver：建议创建一个专用 API 用户，仅授予“资产/节点”的增改查权限

### 清理历史遗留“空名字目录”(0)

如果你之前跑过旧版本脚本，可能会看到资产树里出现大量“没有名字的文件夹(0)”。
这是因为节点创建时字段不全（例如只写了 `value`），但 UI 用 `name` 渲染目录名，导致显示为空。

（已移除：fix/cleanup 空名节点等清理功能；如需排障请使用 `--probe-nodes-api`）

### Probe 排障（强烈建议保留）

当你怀疑 JumpServer v4 的 nodes 行为与预期不一致时，用下面命令获取“真实 API 行为”：

```bash
python3 ./scritps/jumpserver_sync.py --probe-nodes-api
```


## 2) `network_prod_soso_apne1.sh`（prod-soso 网络初始化）

### 目标

在 `shared-infa/terraform/prod-soso/ap-northeast-1` 下，按依赖顺序初始化网络基础设施：

- tfstate backend（S3 + DynamoDB lock，可选）
- VPC + subnets
- NAT gateway（在 `public-alb` 子网创建，并把私网路由表指向 NAT）
- security groups（backend + bigdata）

### 用法

- **全量执行（推荐）**：

```bash
./scritps/network_prod_soso_apne1.sh
```

- **跳过 backend（你已经 bootstrap 过 S3/DynamoDB 时）**：

```bash
./scritps/network_prod_soso_apne1.sh --skip-backend
```

- **只跑某一步**：

```bash
./scritps/network_prod_soso_apne1.sh --only-backend
./scritps/network_prod_soso_apne1.sh --only-vpc
./scritps/network_prod_soso_apne1.sh --only-nat
./scritps/network_prod_soso_apne1.sh --only-sg
```

## 3) `network_prod_ops_apne1.sh`（prod-ops 网络初始化）

### 目标

在 `shared-infa/terraform/prod-ops/ap-northeast-1` 下，按依赖顺序初始化网络基础设施：

- tfstate backend（S3 + DynamoDB lock，可选）
- VPC + subnets
- NAT gateway
- security groups
- Route53 private zone（给 Jenkins/Jumpserver 的私有域名打基础；可选）

### 用法

- **全量执行（推荐）**：

```bash
./scritps/network_prod_ops_apne1.sh
```

- **跳过 backend（你已经 bootstrap 过 S3/DynamoDB 时）**：

```bash
./scritps/network_prod_ops_apne1.sh --skip-backend
```

- **跳过 private zone（你暂时不需要私有域名）**：

```bash
./scritps/network_prod_ops_apne1.sh --skip-private-zone
```

- **只跑某一步**：

```bash
./scritps/network_prod_ops_apne1.sh --only-backend
./scritps/network_prod_ops_apne1.sh --only-vpc
./scritps/network_prod_ops_apne1.sh --only-nat
./scritps/network_prod_ops_apne1.sh --only-sg
./scritps/network_prod_ops_apne1.sh --only-private-zone
```

## 1) `jumpserver_prod_ops_apne1.sh`（Jumpserver）

### 目标

在 `shared-infa/terraform/prod-ops/ap-northeast-1` 下，管理 Jumpserver 相关资源：

- 前置依赖：先跑 `./scritps/network_prod_ops_apne1.sh`
- Jumpserver EC2
- internal ALB -> Jumpserver
- Route53 private DNS alias -> Jumpserver ALB（可选）

### 用法

- **全量执行（推荐）**：

```bash
./scritps/jumpserver_prod_ops_apne1.sh
```

- **重建 Jumpserver（替换实例并刷新 ALB target）**：

```bash
./scritps/jumpserver_prod_ops_apne1.sh --rebuild
```

- **销毁 Jumpserver（按依赖倒序销毁：Route53 → ALB → EC2）**：

```bash
./scritps/jumpserver_prod_ops_apne1.sh --destroy
```

- **跳过 Route53（你只想先把 ALB/实例跑起来）**：

```bash
./scritps/jumpserver_prod_ops_apne1.sh --no-route53
```

### 排障/拆分执行

- **只动某一层**：

```bash
./scritps/jumpserver_prod_ops_apne1.sh --only-ec2
./scritps/jumpserver_prod_ops_apne1.sh --only-alb
./scritps/jumpserver_prod_ops_apne1.sh --only-route53
```

（如需“全链路基础设施”，请用 `./scritps/network_prod_ops_apne1.sh`）

#### 定点销毁（只销毁某一层）

> 场景：你只想删掉某一层资源（例如只删 EC2 重新建），不想动其他层。

```bash
./scritps/jumpserver_prod_ops_apne1.sh --destroy --only-ec2
./scritps/jumpserver_prod_ops_apne1.sh --destroy --only-alb
./scritps/jumpserver_prod_ops_apne1.sh --destroy --only-route53
```

说明：

- `--destroy --only-ec2`：只 `destroy` Jumpserver EC2 模块，不会自动销毁 ALB/Route53
- `--destroy --only-alb`：只 `destroy` ALB 模块（前提：target/依赖资源允许被销毁）
- `--destroy --only-route53`：只 `destroy` Route53 记录（`--only-route53` 不能与 `--no-route53` 同时使用）

> 注意：`--destroy` 与 `--rebuild` **互斥**，不要同时使用。

### 脚本到底 cd 到哪些目录、执行了哪些命令？

以下命令都以**仓库根目录**为起点（即 `REPO_ROOT`），环境为 `prod-ops/ap-northeast-1`：

#### A) 默认全链路（不带 `--rebuild/--only-*`）

脚本会依次进入这些 terragrunt 模块目录并执行：

- **0) backend（可选）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/bootstrap/state`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt init -input=false
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve
```

- **1) VPC**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/network/vpc`
  - **执行**：同上 `init` + `apply`

- **2) NAT**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/public/nat_gateway`
  - **执行**：同上 `init` + `apply`

- **3) Security Groups**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/security_groups`
  - **执行**：同上 `init` + `apply`

- **4) Jumpserver EC2**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/devops-01/ec2/jumpserver`
  - **执行**：同上 `init` + `apply`

- **5) internal ALB -> Jumpserver**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/public/alb/jumpserver`
  - **执行**：同上 `init` + `apply`

- **6) Route53（可选；如未传 `--no-route53`）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/route53/jumpserver`
  - **执行**：同上 `init` + `apply`

#### B) 定点模式（带 `--rebuild` 或 `--only-*`，默认不跑 VPC/NAT/SG）

脚本会先对“相关模块”做 init，然后按选择 apply：

- **init 阶段（总会执行）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/devops-01/ec2/jumpserver`
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/public/alb/jumpserver`
  - （可选）**cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/route53/jumpserver`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt init -input=false
```

- **`--rebuild` 的核心命令（替换实例）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/devops-01/ec2/jumpserver`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve -replace='aws_instance.this["jumpserver01"]'
```

- **刷新 ALB target（默认会做，除非 `--only-ec2` 或 `--only-route53`）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/public/alb/jumpserver`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve
```

- **更新 Route53（默认会做，除非 `--no-route53` 或只选了 `--only-ec2/--only-alb`）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/route53/jumpserver`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve
```

### 常见说明

- Route53 记录名/zone_id 不需要你手工传环境变量；当前实现通过 `terragrunt dependency` 从 `private_zone` 获取 zone 信息，并从 ALB 模块获取别名目标。
 - `--rebuild` 使用 `terraform apply -replace='aws_instance.this["jumpserver01"]'` 达到“强制替换实例”的效果；然后 re-apply ALB 模块，target attachment 会自动切到新实例。

## 2) `jenkins_prod_ops_apne1.sh`（Jenkins：创建/更新/重建/刷新 target）

### 目标

在 `shared-infa/terraform/prod-ops/ap-northeast-1` 下，管理 Jenkins 相关资源：

- Jenkins EC2（模块：`devops-01/ec2/jenkins`）
- internal ALB -> Jenkins（模块：`public/alb/jenkins`，target_type=instance，target=jenkins instance id）
- Route53 private DNS alias -> Jenkins ALB（模块：`route53/jenkins`，可选）

### 用法

- **创建/更新 Jenkins（不强制重建）**：

```bash
./scritps/jenkins_prod_ops_apne1.sh
```

- **强制重建 Jenkins（替换 `aws_instance.this["jenkins-01"]`）并刷新 ALB target**：

```bash
./scritps/jenkins_prod_ops_apne1.sh --rebuild
```

- **销毁 Jenkins（按依赖倒序销毁：Route53 → ALB → EC2 → IAM）**：

```bash
./scritps/jenkins_prod_ops_apne1.sh --destroy
```

- **只动某一层（排障用）**：

```bash
./scritps/jenkins_prod_ops_apne1.sh --only-ec2
./scritps/jenkins_prod_ops_apne1.sh --only-alb
./scritps/jenkins_prod_ops_apne1.sh --only-route53
```

#### 定点销毁（只销毁某一层）

```bash
./scritps/jenkins_prod_ops_apne1.sh --destroy --only-ec2
./scritps/jenkins_prod_ops_apne1.sh --destroy --only-alb
./scritps/jenkins_prod_ops_apne1.sh --destroy --only-route53
```

说明：

- `--destroy --only-ec2`：只销毁 Jenkins 实例/网卡/挂载，**保留 `/data/apps/jenkins/data` 对应的 EBS 数据盘**（因为数据盘 `prevent_destroy=true`）
- `--destroy --only-alb`：只 `destroy` ALB 模块
- `--destroy --only-route53`：只 `destroy` Route53 记录（`--only-route53` 不能与 `--no-route53` 同时使用）

- **完全跳过 Route53**：

```bash
./scritps/jenkins_prod_ops_apne1.sh --no-route53
```

> 注意：`--destroy` 与 `--rebuild` **互斥**，不要同时使用。

### 脚本到底 cd 到哪些目录、执行了哪些命令？

同样以**仓库根目录**为起点，Jenkins 脚本涉及的模块目录是：

- `shared-infa/terraform/prod-ops/ap-northeast-1/devops-01/ec2/jenkins`
- `shared-infa/terraform/prod-ops/ap-northeast-1/public/alb/jenkins`
- `shared-infa/terraform/prod-ops/ap-northeast-1/route53/jenkins`（可选）

#### A) 创建/更新（不带 `--rebuild`）

脚本会依次对上述目录执行：

```bash
TG_NON_INTERACTIVE=true terragrunt init -input=false
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve
```

#### B) 重建（`--rebuild`）

- **替换 Jenkins 实例**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/devops-01/ec2/jenkins`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve -replace='aws_instance.this["jenkins-01"]'
```

- **刷新 ALB target（把 target attachment 切到新 instance id）**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/public/alb/jenkins`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve
```

- **可选更新 Route53**
  - **cd**：`shared-infa/terraform/prod-ops/ap-northeast-1/route53/jenkins`
  - **执行**：

```bash
TG_NON_INTERACTIVE=true terragrunt apply -auto-approve
```

### 常见说明

- `--rebuild` 使用 `terraform apply -replace='aws_instance.this["jenkins-01"]'` 达到“强制替换实例”的效果；然后 re-apply ALB 模块，`aws_lb_target_group_attachment` 会自动指向新的 instance id。

## 5) `yunshu_prod_ops_apne1.sh`（Yunshu）

### 目标

在 `shared-infa/terraform/prod-ops/ap-northeast-1` 下，创建/更新/重建 devops-02 的 yunshu EC2：

- 前置依赖：先跑 `./scritps/network_prod_ops_apne1.sh`
- Yunshu EC2：`devops-02/ec2/yunshu`

### 用法

```bash
./scritps/yunshu_prod_ops_apne1.sh
./scritps/yunshu_prod_ops_apne1.sh --rebuild
```

## 6) `bigdata_prod_soso_apne1.sh`（prod-soso Bigdata）

### 目标

在 `shared-infa/terraform/prod-soso/ap-northeast-1` 下，初始化 bigdata 子网相关资源：

- Bigdata 安全组：`bigdata/security_groups`
- Bigdata EC2：`bigdata/ec2/*`（ansible / hadoop01 / hadoop02 / starrocks / dolphin / datamart / collector / sync）

### 用法

```bash
./scritps/bigdata_prod_soso_apne1.sh
./scritps/bigdata_prod_soso_apne1.sh --only-sg
./scritps/bigdata_prod_soso_apne1.sh --only-ec2
```

## 6.1) `crawler_prod_soso_apne1.sh`（prod-soso Crawler）

### 目标

在 `shared-infa/terraform/prod-soso/ap-northeast-1/backend/ec2/crawler` 下统一管理 Crawlab 节点：

- `crawler-master`
- `crawler-worker`

### 用法

```bash
./scritps/crawler_prod_soso_apne1.sh                       # apply/update master + worker
./scritps/crawler_prod_soso_apne1.sh --rebuild             # 强制替换实例，重跑 user_data
./scritps/crawler_prod_soso_apne1.sh --destroy             # 销毁 worker -> master
./scritps/crawler_prod_soso_apne1.sh --only-master         # 只操作 master
./scritps/crawler_prod_soso_apne1.sh --only-worker         # 只操作 worker
./scritps/crawler_prod_soso_apne1.sh --destroy --only-worker
```

### 说明

- `--destroy` 默认按依赖倒序：先删 worker，再删 master
- `--rebuild` 会自动读取 state 里的 `aws_instance.this[...]` 并逐个 `-replace`
- `--destroy --only-worker`：只删除 worker，保留 master

## 7) `bigdata_init_ansible_prod_soso_apne1.sh`（初始化 + Ansible 控制机）

### 目标

初始化 bigdata 基础（为后续 Ansible/部署做准备）：

- SG：`bigdata/security_groups`
- IAM：`bigdata/iam/ansible_instance_profile`
- EC2：`bigdata/ec2/ansible`（Ansible 控制机）

### 用法

```bash
./scritps/bigdata_init_ansible_prod_soso_apne1.sh
./scritps/bigdata_init_ansible_prod_soso_apne1.sh --destroy
```

## 7.1) `bigdata_aws_hosts_prod_soso_apne1.sh`（创建 bigdata 主机（AWS））

### 目标

将你提供的 UCLOUD 主机清单落成 AWS EC2（均在 `private-bigdata` 子网）：

- Hadoop：5 台（`aws-bd-hadoop-node-1..5`）
- StarRocks：3 台（`aws-bd-starrocks-node-1..3`）

说明：

- 当前 `prod-soso` VPC CIDR 是 `172.20.0.0/16`，你贴的 `172.16.*` IP 不属于该网段，因此脚本默认 **不固定私网 IP**（由 AWS 自动分配）。
- `aws-hadoop/aws-starrocks` 目录是从原 `uc-*` 改名迁移而来：如果你之前已经在 `uc-*` 目录创建过资源，目录改名会导致远端 state key 变化。
  - **测试环境建议**：先在旧目录 `destroy`，再用新目录 `apply`
  - 或者做 `terragrunt state mv` / `import`（需要你明确要保留哪些资源）

### 用法

```bash
./scritps/bigdata_aws_hosts_prod_soso_apne1.sh
./scritps/bigdata_aws_hosts_prod_soso_apne1.sh --destroy        # 仅删除 8 台主机（推荐）
./scritps/bigdata_aws_hosts_prod_soso_apne1.sh --destroy --sg   # 删除 8 台主机 + bigdata 安全组（谨慎）
```

## 8) `vpc_peering_prod_ops_to_prod_soso_apne1.sh`（prod-ops ↔ prod-soso VPC 打通）

### 目标

建立 prod-ops 与 prod-soso 的 VPC Peering，并配置**双向路由**与**DNS resolution**：

- Peering：`shared-infa/terraform/prod-ops/ap-northeast-1/network/vpc_peering/prod-ops-to-prod-soso`
- Routes（ops -> soso）：`shared-infa/terraform/prod-ops/ap-northeast-1/network/vpc_peering_routes/prod-ops-to-prod-soso`
- Routes（soso -> ops）：`shared-infa/terraform/prod-ops/ap-northeast-1/network/vpc_peering_routes/prod-soso-to-prod-ops`

### 用法

```bash
./scritps/vpc_peering_prod_ops_to_prod_soso_apne1.sh
```

### 备注（很重要）

该脚本只负责 **网络层（peering+routes）**，最终能否连通还取决于两边 **Security Group / NACL** 是否放行对应端口。
