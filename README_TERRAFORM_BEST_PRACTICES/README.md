### Terraform/Terragrunt 最佳实践项目（ops-iac 实践案例与解决方案）

本文档把 `ops-iac` 作为一套可复用的 **Terraform/Terragrunt 最佳实践案例库**来讲清楚。你可以把它直接当作知识库/文档输出使用。

---

### 📖 目录

- 🚀 **5分钟快速上手**
- 🎯 **项目背景与目标**
- 🏗 **设计原则（为什么这么设计）**
- 📁 **仓库结构与职责划分**
- 🔧 **配置详解：从根到叶子**
- 🔄 **核心工作流**
- 🤖 **CI/CD 最佳实践**
- 🔒 **安全与合规**
- ✅ **生产就绪检查清单**
- 🧪 **实战实验：从0到1跑通一条链路**
- 📦 **模块开发指南**
- 📈 **版本升级 SOP**
- ❓ **排障 FAQ**

---

### 🚀 5分钟快速上手

先别管原理，跟着做一遍，感受一下：

> 强烈建议：**不要在 prod 环境练习 apply**。第一次学习请复制一份 live 环境目录做 `learn-sandbox`。

```bash
# 1) 确认身份（千万别在 prod 练）
aws sts get-caller-identity

# 2) 进入仓库 live 根目录
cd /Users/samson/Desktop/ops-iac/shared-infa/terraform

# 3) 创建沙箱环境目录（复制 prod-soso 改成 learn-sandbox）
cp -R prod-soso learn-sandbox

# 4) 【必须】修改 learn-sandbox/account.hcl 里的账号信息（指向你的测试账号）
#    - account_name     改成 learn-sandbox
#    - aws_account_id   改成你的测试账号
#    - common_tags.vertical 也可以改成 learn

# 5) 先 bootstrap：创建 S3 bucket 和 DynamoDB 锁表（bootstrap 目录用 local backend）
cd learn-sandbox/ap-northeast-1/bootstrap/state
terragrunt init
terragrunt apply

# 6) 部署一个最简单的 S3 bucket（调用本地 demo 模块）
cd ../../learn/s3-bucket-demo
terragrunt plan
terragrunt apply
terragrunt output  # 看到 bucket_arn 就成功了
terragrunt destroy # 练习完记得清理
```

你刚刚完成了：

- ✅ bootstrap（远端 state 存储与锁）
- ✅ 调用一个自定义模块
- ✅ 完整的 `plan/apply/output/destroy` 流程

---

### 🎯 项目背景与目标

#### 我们曾经踩过的坑

在多账号、多区域、多业务线的云上基础设施里，只用 Terraform “直接写资源并在一个目录里 apply”会遇到：

| 问题 | 现象 | 后果 |
| --- | --- | --- |
| 状态管理混乱 | state 命名不统一（`vpc.tfstate` / `vpc-2024.tfstate`） | 找不到 state，不知道当前真实状态 |
| 并发冲突 | 多人同时 apply，state 损坏 | 恢复 state 费时费力，团队互相埋怨 |
| 环境漂移 | prod/stage 参数不一致，但没人记得 diff 在哪 | 上线就炸，回滚困难 |
| 模块复制粘贴 | 每个项目 copy 一份 VPC 代码，改出多个版本 | 安全补丁没法统一升级，审计痛苦 |

#### 本仓库的目标

- **Terragrunt 做编排**：统一 provider、remote state、锁、inputs 合并、依赖关系、批量执行
- **Terraform 做模块化**：把 VPC/EKS/EC2/RDS 等能力沉淀为模块库
- **版本化演进**：模块升级通过 tag/version 推进，避免“漂移式升级”
- **面向生产可运营**：可审计、可回滚、可扩展、可持续演进

---

### 🏗 设计原则（为什么这么设计）

#### 原则1：分离关注点（Separation of Concerns）

**为什么：**

- modules 只做“能力封装”，不关心 prod/stage
- live 只做“环境实例化”，不写大段资源定义

**反模式对比：**

| 正确做法 | 错误做法 | 为什么错 |
| --- | --- | --- |
| modules 里定义资源，live 里传参 | live 目录里直接写 `aws_vpc` 资源 | 换个环境就得复制粘贴，升级时要改很多处 |
| modules 用 version tag 固定 | modules 指向 `main/master` | 无法控制变更，plan 结果漂移 |

#### 原则2：状态隔离（State Isolation）

**为什么：**

- 每个 stack 独立 state，互不影响
- state key 与目录路径绑定，一眼就能找到

```hcl
# 为什么用 path_relative_to_include()？
# - 保证 state key 与目录结构严格对应：network/vpc 的 state 就在 network/vpc/terraform.tfstate
# - 避免人工命名错误导致 state 混乱
# - 迁移/查找时能直接通过目录定位 state
remote_state {
  backend = "s3"
  config = {
    key = "${path_relative_to_include()}/terraform.tfstate"
  }
}
```

**反模式对比：**

| 正确做法 | 错误做法 | 后果 |
| --- | --- | --- |
| 每个 stack 独立 state | 整个环境一个 state | 并发冲突，一个错误影响全局 |
| 目录即 state key | 自定义 state 文件名 | 3个月后没人记得对应关系 |

#### 原则3：不可变模块（Immutable Modules）

**为什么：**

- live 必须通过 `ref=vX.Y.Z` 固定模块版本
- 严禁指向 `main`（否则今天 plan 能过，明天就炸）

```hcl
# ✅ 正确：固定版本
terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/vpc?ref=v1.2.3"
}

# ❌ 错误：指向 main/master
terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/vpc?ref=main"
}
```

#### 原则4：误操作保护

**为什么：**

- 人在疲劳时容易犯错，让工具帮我们拦住

```hcl
# provider 里写死 allowed_account_ids：只允许操作这个账号
provider "aws" {
  allowed_account_ids = ["123456789012"]
}
```

---

### 📁 仓库结构与职责划分

#### 顶层目录

> 注意：本仓库脚本目录真实名字是 `scritps/`（历史原因保留）。

```text
ops-iac/
├── README.md
├── README_TERRAFORM_BEST_PRACTICES/
│   └── README.md
├── shared-infa/
│   ├── terraform/                              # Terragrunt live（按账号/区域/层分组）
│   └── jenkins/                                # Jenkins Pipeline 样例
├── shared-terraform-modules/                   # Terraform 模块库（可复用、可版本化）
├── sosovalue-bigdata-ansible/                  # Ansible（大数据编排）
├── alert-service/                              # 告警服务（语音/Lark/回调）
└── scritps/                                    # 运维脚本（历史目录名保留）
```

#### 核心分工

| 目录 | 职责 | 包含什么 |
| --- | --- | --- |
| `shared-infa/terraform/` | 环境实例化层 | 给模块传参、声明依赖、控制部署顺序 |
| `shared-terraform-modules/` | 能力沉淀层 | 封装模块，供多环境复用 |

---

### 🔧 配置详解：从根到叶子

#### 1) 根 Terragrunt：统一 provider + remote_state

文件：`shared-infa/terraform/terragrunt.hcl`

> 下面代码片段来自仓库真实文件（有删减），建议你对照理解。

```hcl
locals {
  # 自动向上查找 account.hcl/region.hcl/env.hcl 并合并
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
provider "aws" {
  region = "${local.region_vars.locals.aws_region}"

  # 安全护栏：只允许操作该账号
  allowed_account_ids = ["${local.account_vars.locals.aws_account_id}"]

  default_tags {
    tags = {
      vertical    = "${local.account_vars.locals.common_tags.vertical}"
      project     = "${local.account_vars.locals.common_tags.project}"
      environment = "${local.environment_vars.locals.environment_tags.environment}"
      org         = "${local.account_vars.locals.common_tags.org}"
      tf_modules  = "${local.environment_vars.locals.tf_modules_version}"
    }
  }
}
EOF
}

remote_state {
  backend = "s3"
  config = {
    encrypt = true
    bucket  = format("terraform-state-%s-%s-%s",
      local.account_vars.locals.account_name,
      local.account_vars.locals.aws_account_id,
      local.region_vars.locals.aws_region
    )

    # 关键设计：state key 与目录路径绑定
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = local.region_vars.locals.aws_region
    dynamodb_table = "terraform-locks"
  }
}
```

#### 2) 分层变量配置

**为什么用三层配置？**

- `account.hcl`：账号级不变信息（账号ID、全局标签）
- `region.hcl`：区域级信息（region、region别名）
- `env.hcl`：环境级变量（模块版本、环境特有开关）

`account.hcl` 示例（仓库真实结构）：

```hcl
locals {
  account_name   = "prod-soso"
  aws_account_id = "619071311647"
  common_tags = {
    vertical = "soso"
    project  = "default"
    org      = "aws"
  }
}
```

`env.hcl` 示例（仓库真实结构）：

```hcl
locals {
  environment_tags  = { environment = "prod" }
  tf_modules_version = "v1.0.39"  # 统一控制模块版本

  # 默认值（子目录可以覆盖）
  skip_outputs = false
}
```

#### 3) 实例化一个模块（live 目录）

```hcl
include "root" {
  path = find_in_parent_folders()
}

terraform {
  # 固定版本（生产推荐）
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/security_groups?ref=${local.environment_vars.locals.tf_modules_version}"
}

# 依赖上游（VPC）
dependency "network" {
  config_path = "../../network/vpc"

  # mock_outputs 只用于 plan/validate；apply 时必须真实存在
  mock_outputs_allowed_terraform_commands = ["validate", "plan"]
  mock_outputs = {
    vpc_id = "vpc-xxxxxxxx"
  }
}

inputs = {
  vpc_id = dependency.network.outputs.vpc_id
}
```

---

### 🔄 核心工作流

#### 本地开发流程

```bash
# 1) 进入具体 stack 目录
cd /Users/samson/Desktop/ops-iac/shared-infa/terraform/prod-soso/ap-northeast-1/network/vpc

# 2) 查看变更
terragrunt plan

# 3) 确认后执行
terragrunt apply

# 4) 查看输出
terragrunt output
```

#### 批量操作（谨慎使用）

```bash
# 在某个层目录执行
cd /Users/samson/Desktop/ops-iac/shared-infa/terraform/prod-soso/ap-northeast-1/backend

# 批量 plan（建议先看整体影响）
terragrunt run-all plan --terragrunt-parallelism 2

# 批量 apply（生产环境必须审批）
terragrunt run-all apply
```

**批量操作风险控制：**

- 永远先 `run-all plan` 再看 diff
- 并发数不要太大（容易 API 限流）
- 关键环境（prod）禁止随手 `run-all apply`

---

### 🤖 CI/CD 最佳实践

> 仓库已有 `shared-infa/jenkins/Jenkinsfile*`，这里给一个可复制的最小流水线骨架。

```groovy
pipeline {
  stages {
    stage('Check') {
      steps {
        sh 'terraform fmt -check'
        sh 'terraform validate'
      }
    }
    stage('Plan') {
      steps {
        sh 'terragrunt plan -out=tfplan'
        archiveArtifacts 'tfplan'
      }
    }
    stage('Approval') {
      when { branch 'main' }
      steps {
        input message: 'Apply to production?', ok: 'Yes, apply'
      }
    }
    stage('Apply') {
      steps {
        sh 'terragrunt apply tfplan'
      }
    }
  }
}
```

---

### 🔒 安全与合规

#### 必须做到的三件事

- **密钥管理**：
  - ❌ 不要在代码里写明文密码
  - ✅ 使用 AWS Secrets Manager / SSM Parameter Store

- **state 安全**（S3 bucket 必须配置）：
  - 加密（AES256 或 KMS）
  - 版本控制（可回溯）
  - 阻止公开访问
  - Deny non-TLS 策略

- **最小权限**：
  - CI 执行角色只能操作特定目录/特定资源
  - 避免全账号管理员权限

---

### ✅ 生产就绪检查清单

#### 基础配置

- [ ] 所有模块用了固定版本（`ref=vX.Y.Z`），没有指向 `main/master`
- [ ] provider 配置了 `allowed_account_ids`（防止跨账号误操作）
- [ ] S3 bucket 开启了版本控制 + 加密 + deny non-TLS
- [ ] DynamoDB 锁表已创建并正确引用

#### 安全合规

- [ ] 敏感信息通过外部系统注入（不在代码里明文）
- [ ] CI 执行角色按目录最小权限授权
- [ ] 所有 apply 记录可追溯（谁/何时/对哪个 stack）

#### 可运维性

- [ ] 关键模块都有 README（输入/输出/示例）
- [ ] 制定了版本升级 SOP（见下文）
- [ ] 配置了定期 drift 检测（定期 `run-all plan`）

---

### 🧪 实战实验：从0到1跑通一条链路

#### 实验环境准备

```bash
# 1) 确认身份
aws sts get-caller-identity

# 2) 进入仓库
cd /Users/samson/Desktop/ops-iac/shared-infa/terraform

# 3) 创建学习环境
cp -R prod-soso learn-sandbox
```

#### 实验1：bootstrap（必须第一个做）

目的：创建 S3 bucket 和 DynamoDB 锁表

```bash
cd learn-sandbox/ap-northeast-1/bootstrap/state
terragrunt init
terragrunt apply
```

验证：

```bash
aws s3 ls | grep terraform-state
aws dynamodb describe-table --table-name terraform-locks
```

#### 实验2：部署 VPC

```bash
cd ../../network/vpc
terragrunt plan
terragrunt apply
terragrunt output
```

#### 实验3：部署安全组（理解 dependency）

> 仓库里 `prod-soso/.../backend/security_groups` 已经是一个很好的真实例子（包含 dependency + mock_outputs）。

```bash
cd ../../backend/security_groups
terragrunt plan
```

为什么 `plan` 可能能过，但 `apply` 会失败？

- 因为 `mock_outputs` 只服务于 plan/validate
- `apply` 时必须依赖上游真实输出

正确顺序：先 apply `network/vpc`，再 apply `security_groups`。

---

### 📦 模块开发指南

#### 写一个最小模块（demo-s3-bucket）

模块目录：`shared-terraform-modules/demo-s3-bucket/`

- `versions.tf`：锁定版本
- `variables.tf`：明确输入
- `main.tf`：最小实现
- `outputs.tf`：明确输出

> 仓库已包含该 demo 模块，供学习使用。

#### 在 live 中调用（learn/s3-bucket-demo）

stack 路径（仓库会提供一个可复制的示例）：

- `shared-infa/terraform/prod-soso/ap-northeast-1/learn/s3-bucket-demo/terragrunt.hcl`

你复制 `prod-soso` 成 `learn-sandbox` 后，这个 stack 也会一并复制过去。

---

### 📈 版本升级 SOP

场景：把模块版本从 `v1.0.0` 升级到 `v1.1.0`

1) 在测试环境修改 `env.hcl`：

```hcl
locals {
  # tf_modules_version = "v1.0.0"
  tf_modules_version = "v1.1.0"
}
```

2) 按依赖链逐个 plan：

```bash
cd network/vpc && terragrunt plan
cd ../security_groups && terragrunt plan
```

3) plan 符合预期再 apply（生产必须审批 + 低峰期 + 可回滚）。

---

### ❓ 排障 FAQ

#### Q1：`terragrunt apply` 报 `AccessDenied: Access Denied`

可能原因：

- 还没 bootstrap（bucket/table 不存在）
- 当前角色权限不足

解决：

```bash
aws s3 ls | grep terraform-state
aws sts get-caller-identity

cd bootstrap/state
terragrunt apply
```

#### Q2：plan 能过，apply 失败

最常见原因：下游使用了 `mock_outputs`，但上游还没真实部署。

验证：

```bash
# 看 terragrunt.hcl 里的 dependency/mock_outputs
cat terragrunt.hcl | sed -n '1,120p'

# 确认上游输出能读到
cd ../../network/vpc
terragrunt output
```

#### Q3：锁冲突

现象：

```text
Error: Error acquiring the state lock
```

解决：

- 确认没有并发 apply
- 如果确定没有运行中的 apply，再考虑 `force-unlock`（非常谨慎）

#### Q4：操作到错误账号

现象：plan/apply 直接报错

原因：`allowed_account_ids` 拦住了（这是好事）

解决：切换到正确的 AWS_PROFILE 后重试。
