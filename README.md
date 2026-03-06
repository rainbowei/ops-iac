### ops-iac（Terraform/Terragrunt 最佳实践案例库）

本仓库用于沉淀基础设施即代码（IaC）的**实践案例**与**解决方案模板**，核心技术栈为 **Terraform + Terragrunt**，并配套 Jenkins/Ansible/Kubernetes 部署样例与运维脚本（面向学习与生产实践）。

#### 主要目录

- `shared-infa/terraform/`: Terragrunt live 配置（按 account / region / layer 组织）
- `shared-terraform-modules/`: Terraform 可复用模块（module library）
- `shared-infa/jenkins/`: Jenkins Pipeline（批量/大数据/通用）
- `sosovalue-bigdata-ansible/`: 大数据 Ansible 编排
- `alert-service/`: 告警回调/语音/Lark 通知服务示例
- `scritps/`: 运维脚本与工具（历史原因目录名保留）
