# EKS 集群输出

output "cluster_id" {
  description = "EKS 集群 ID"
  value       = aws_eks_cluster.this.id
}

output "cluster_arn" {
  description = "EKS 集群 ARN"
  value       = aws_eks_cluster.this.arn
}

output "cluster_name" {
  description = "EKS 集群名称"
  value       = aws_eks_cluster.this.name
}

output "cluster_version" {
  description = "EKS Kubernetes 版本"
  value       = aws_eks_cluster.this.version
}

output "cluster_endpoint" {
  description = "EKS API Server 端点"
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  description = "EKS 集群 CA 证书 (Base64)"
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "EKS 集群安全组 ID"
  value       = aws_security_group.cluster.id
}

output "node_security_group_id" {
  description = "EKS 节点安全组 ID"
  value       = aws_security_group.node.id
}

output "cluster_iam_role_arn" {
  description = "EKS 集群 IAM 角色 ARN"
  value       = aws_iam_role.cluster.arn
}

output "node_iam_role_arn" {
  description = "EKS 节点 IAM 角色 ARN"
  value       = aws_iam_role.node.arn
}

output "oidc_provider_arn" {
  description = "OIDC Provider ARN (用于 IRSA)"
  value       = var.enable_irsa ? aws_iam_openid_connect_provider.this[0].arn : null
}

output "oidc_provider_url" {
  description = "OIDC Provider URL"
  value       = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

output "node_groups" {
  description = "节点组信息"
  value = {
    for k, v in aws_eks_node_group.this : k => {
      arn    = v.arn
      status = v.status
    }
  }
}

# VPC CNI 自定义网络配置输出 (用于 kubectl 创建 ENIConfig)
output "eniconfig_manifests" {
  description = "ENIConfig YAML manifests (用于 VPC CNI 自定义网络)"
  value = var.enable_custom_networking && length(var.pod_subnet_ids) > 0 ? [
    for idx, subnet_id in var.pod_subnet_ids : <<-EOT
---
apiVersion: crd.k8s.amazonaws.com/v1alpha1
kind: ENIConfig
metadata:
  name: ${element(data.aws_subnet.pod[*].availability_zone, idx)}
spec:
  securityGroups:
    - ${aws_security_group.node.id}
  subnet: ${subnet_id}
EOT
  ] : []
}

# 获取 Pod 子网信息
data "aws_subnet" "pod" {
  count = var.enable_custom_networking ? length(var.pod_subnet_ids) : 0
  id    = var.pod_subnet_ids[count.index]
}

# kubeconfig 配置
output "kubeconfig" {
  description = "kubectl 配置命令"
  # aws_region.current.name 在新版 AWS Provider 中已标记为 deprecated，改用 current.id（即 region 名称）
  value       = "aws eks update-kubeconfig --region ${data.aws_region.current.id} --name ${aws_eks_cluster.this.name}"
}

data "aws_region" "current" {}

