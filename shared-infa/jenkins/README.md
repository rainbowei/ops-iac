# Jenkins Terraform 部署 Pipeline

使用 **Active Choices Plugin** 实现参数联动选择。

## 目录结构

```
jenkins/
├── Jenkinsfile       # 单资源部署 (参数联动)
├── Jenkinsfile-batch # 批量部署 (多选资源)
├── Jenkinsfile-bigdata # Bigdata 专用（初始化 ansible / 创建或删除 8 台主机）
├── Jenkinsfile-bigdata-ansible # Bigdata Ansible 专用（push key / ping / 更新 hosts.yml）
└── README.md
```

---

## 前置配置

### 1. 需要安装的插件

**Manage Jenkins** → **Manage Plugins** → **Available**

搜索并安装：
- ✅ **Active Choices Plug-in** (参数联动)
- ✅ **Credentials Plugin** (已内置)

> 注意：不需要 SSH Agent Plugin，Pipeline 使用内置的 `withCredentials` 实现 SSH 连接。

### 2. 配置全局环境变量

**Manage Jenkins** → **Configure System** → **Global properties**

勾选 **Environment variables**，添加：

| 名称 | 值 | 说明 |
|------|-----|------|
| `TERRAFORM_SERVER` | `52.194.252.71` | Terraform 服务器 IP |
| `TERRAFORM_BASE_PATH` | `/data/ops-iac/shared-infa/terraform` | Terraform 目录路径 |

### 3. 配置 SSH 凭证

**Manage Jenkins** → **Manage Credentials** → **System** → **Global credentials (unrestricted)**

点击 **Add Credentials**：

| 字段 | 值 |
|------|-----|
| Kind | **SSH Username with private key** |
| ID | `terraform-server-ssh` |
| Username | `root` |
| Private Key | Enter directly → 粘贴私钥内容 |

---

## 创建 Pipeline Job

### 单资源部署

1. **New Item** → 输入名称 `terraform-deploy` → 选择 **Pipeline**
2. **Pipeline** 配置：
   - **Definition**: Pipeline script from SCM
   - **SCM**: Git
   - **Repository URL**: `git@github.com:sosovalue-tech/ops-iac.git`
   - **Branch**: `*/main`
   - **Script Path**: `shared-infa/jenkins/Jenkinsfile`
3. 保存

### 批量部署

1. **New Item** → 输入名称 `terraform-batch-deploy` → 选择 **Pipeline**
2. **Script Path**: `shared-infa/jenkins/Jenkinsfile-batch`
3. 保存

### Bigdata 主机创建/销毁（推荐单独 Job）

1. **New Item** → 输入名称 `bigdata-hosts` → 选择 **Pipeline**
2. **Pipeline** 配置：
   - **Definition**: Pipeline script from SCM
   - **SCM**: Git
   - **Repository URL**: `git@github.com:sosovalue-tech/ops-iac.git`
   - **Branch**: `*/main`
   - **Script Path**: `shared-infa/jenkins/Jenkinsfile-bigdata`
3. 保存

### Bigdata Ansible（免交互 ping / 同步 hosts.yml）

1. **New Item** → 输入名称 `bigdata-ansible` → 选择 **Pipeline**
2. **Script Path**: `shared-infa/jenkins/Jenkinsfile-bigdata-ansible`
3. 保存

---

## 参数联动效果

```
1. ENVIRONMENT (prod-soso / prod-ops)
        ↓
2. REGION (ap-northeast-1)
        ↓
3. RESOURCE_TYPE (根据环境动态显示)
   - prod-soso: ec2, redis, rds, msk, vpc, security_groups
   - prod-ops: ec2, vpc, security_groups
        ↓
4. RESOURCE_NAME (根据环境+类型动态显示资源列表)
   - 选 ec2 → 显示所有 EC2 主机
   - 选 redis → 显示所有 Redis 实例
   - 选 rds → 显示所有 RDS 数据库
        ↓
5. ACTION (plan / apply / destroy)
```

---

## 使用示例

### 部署单个资源

1. 打开 `terraform-deploy` Job
2. 点击 **Build with Parameters**
3. 依次选择：
   - ENVIRONMENT: `prod-soso`
   - REGION: `ap-northeast-1`
   - RESOURCE_TYPE: `redis`
   - RESOURCE_NAME: `backend/redis/redis-ai-dify`
   - ACTION: `plan`
4. 点击 **Build**
5. 确认 plan 无误后，重新构建选择 `apply`

### 批量部署

1. 打开 `terraform-batch-deploy` Job
2. 选择资源类型后，勾选多个资源
3. 选择 ACTION
4. 点击 Build

---

## 故障排查

### 脚本需要审批

首次运行可能需要审批 Groovy 脚本：

**Manage Jenkins** → **In-process Script Approval** → 点击 **Approve**

### SSH 连接失败

1. 确认凭证 ID 为 `terraform-server-ssh`
2. 确认 Kind 为 **SSH Username with private key**
3. 确认私钥内容正确（包含 `-----BEGIN` 和 `-----END`）
4. 确认 Terraform 服务器可达

### 参数不显示

1. 确认 Active Choices 插件已安装并重启 Jenkins
2. 首次运行需要审批 Groovy 脚本

### 路径不存在

确认目录存在：
```bash
ssh root@52.194.252.71 "ls /data/ops-iac/shared-infa/terraform/prod-soso/ap-northeast-1/"
```
