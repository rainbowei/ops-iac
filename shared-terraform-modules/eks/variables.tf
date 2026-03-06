# EKS 集群配置变量

variable "cluster_name" {
  description = "EKS 集群名称"
  type        = string
}

variable "cluster_version" {
  description = "EKS Kubernetes 版本"
  type        = string
  default     = "1.29"
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

# Node 子网 (EC2 节点运行的子网)
variable "node_subnet_ids" {
  description = "Node 节点所在的子网 ID 列表"
  type        = list(string)
}

# Pod 子网 (用于 VPC CNI 自定义网络，Pod 使用独立子网)
variable "pod_subnet_ids" {
  description = "Pod 所在的子网 ID 列表 (用于 VPC CNI 自定义网络)"
  type        = list(string)
  default     = []
}

# Control Plane 子网 (EKS 控制平面 ENI 所在子网)
variable "control_plane_subnet_ids" {
  description = "Control Plane ENI 所在的子网 ID 列表 (通常与 Node 子网相同)"
  type        = list(string)
  default     = []
}

variable "cluster_endpoint_public_access" {
  description = "是否启用公网访问 EKS API"
  type        = bool
  default     = false
}

variable "cluster_endpoint_private_access" {
  description = "是否启用私网访问 EKS API"
  type        = bool
  default     = true
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "允许公网访问 EKS API 的 CIDR 列表"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

# Node Group 配置
variable "node_groups" {
  description = "托管节点组配置"
  type = map(object({
    instance_types = list(string)
    capacity_type  = optional(string, "ON_DEMAND") # ON_DEMAND 或 SPOT
    disk_size      = optional(number, 100)
    min_size       = number
    max_size       = number
    desired_size   = number
    labels         = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
    tags = optional(map(string), {})
  }))
  default = {}
}

# 集群插件
variable "cluster_addons" {
  description = "EKS 集群插件配置"
  type = map(object({
    addon_version            = optional(string)
    resolve_conflicts        = optional(string, "OVERWRITE")
    service_account_role_arn = optional(string)
    configuration_values     = optional(string)
  }))
  default = {
    coredns = {
      resolve_conflicts = "OVERWRITE"
    }
    kube-proxy = {
      resolve_conflicts = "OVERWRITE"
    }
    vpc-cni = {
      resolve_conflicts = "OVERWRITE"
    }
  }
}

# VPC CNI 自定义网络配置
variable "enable_custom_networking" {
  description = "是否启用 VPC CNI 自定义网络 (Pod 使用独立子网)"
  type        = bool
  default     = false
}

# OIDC Provider
variable "enable_irsa" {
  description = "是否创建 OIDC Provider 用于 IRSA"
  type        = bool
  default     = true
}

# 集群日志
variable "cluster_enabled_log_types" {
  description = "启用的集群日志类型"
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

# 标签
variable "tags" {
  description = "资源标签"
  type        = map(string)
  default     = {}
}

# KMS 加密
variable "cluster_encryption_config" {
  description = "集群加密配置"
  type = object({
    provider_key_arn = string
    resources        = list(string)
  })
  default = null
}

# 安全组
variable "cluster_security_group_additional_rules" {
  description = "额外的集群安全组规则"
  type = map(object({
    description = string
    protocol    = string
    from_port   = number
    to_port     = number
    type        = string
    cidr_blocks = optional(list(string))
    source_security_group_id = optional(string)
  }))
  default = {}
}

variable "node_security_group_additional_rules" {
  description = "额外的节点安全组规则"
  type = map(object({
    description = string
    protocol    = string
    from_port   = number
    to_port     = number
    type        = string
    cidr_blocks = optional(list(string))
    source_security_group_id = optional(string)
  }))
  default = {}
}

