#locals {
  # determine whether a kms key is needed
#  create_kms_key = anytrue([
 #   var.kms_key_id == ""
 # ])

#}

data "aws_caller_identity" "current" {}

# Creates a Redis cluster, parameter and subnet group

locals {
  # 集群模式需要添加 cluster-enabled 参数
  cluster_mode_parameters = var.cluster_mode_enabled ? [
    {
      name  = "cluster-enabled"
      value = "yes"
    }
  ] : []
  
  # 合并用户自定义参数和集群模式参数
  all_parameters = concat(var.parameters, local.cluster_mode_parameters)
}

resource "aws_elasticache_parameter_group" "redis" {
  name        = "${var.name_prefix}-parameter-group"
  description = "Elasticache parameter group for ${var.name_prefix}"
  family      = var.family

  dynamic "parameter" {
    for_each = local.all_parameters
    content {
      name  = parameter.value.name
      value = parameter.value.value
    }
  }

  tags = merge(
    var.tags,
    { "Name" : "${var.name_prefix}-parameter-group" }
  )
}

resource "aws_elasticache_replication_group" "redis" {
  #checkov:skip=CKV_AWS_31:Ensure all data stored in the Elasticache Replication Group is securely encrypted at transit and has auth token https://docs.bridgecrew.io/docs/general_11
  #checkov:skip=CKV_AWS_30:Ensure all data stored in the Elasticache Replication Group is securely encrypted at transit https://docs.bridgecrew.io/docs/general_10
  #checkov:skip=CKV2_AWS_50::Ensure AWS ElastiCache Redis cluster with Multi-AZ Automatic Failover feature set to enabled https://docs.bridgecrew.io/docs/general_10
  replication_group_id       = var.name_prefix
  node_type                  = var.type
  port                       = var.port
  parameter_group_name       = aws_elasticache_parameter_group.redis.name
  at_rest_encryption_enabled = false
  #kms_key_id                 = coalesce(var.kms_key_id, one(module.kms[*].key_arn))
  engine_version             = var.engine_version
  snapshot_retention_limit   = var.snapshot_retention_limit

  subnet_group_name  = aws_elasticache_subnet_group.redis.name
  security_group_ids = var.security_group_ids
  transit_encryption_enabled = true

  # 自动升级次要版本
  auto_minor_version_upgrade = var.auto_minor_version_upgrade

  # 集群模式配置
  # 注意：集群模式必须启用 automatic_failover，Multi-AZ 需要每个节点组至少有 1 个副本
  automatic_failover_enabled = var.cluster_mode_enabled ? true : (var.number_cache_clusters > 1)
  multi_az_enabled           = var.cluster_mode_enabled ? (var.replicas_per_node_group > 0) : (var.number_cache_clusters > 1)

  # 非集群模式: 使用 num_cache_clusters
  num_cache_clusters = var.cluster_mode_enabled ? null : var.number_cache_clusters

  # 集群模式: 使用 num_node_groups 和 replicas_per_node_group
  num_node_groups         = var.cluster_mode_enabled ? var.num_node_groups : null
  replicas_per_node_group = var.cluster_mode_enabled ? var.replicas_per_node_group : null

  description = "Redis cluster for ${var.name_prefix}"
  auth_token  = length(var.password) >= 16 ? var.password : null
  tags = merge(
    var.tags,
    { "Name" : "${var.name_prefix}-cluster" }
  )
}

resource "aws_elasticache_subnet_group" "redis" {
  name        = "${var.name_prefix}-subnet-group"
  description = "Elasticache subnet group for ${var.name_prefix}"
  subnet_ids  = var.subnet_ids

  tags = merge(
    var.tags,
    { "Name" : "${var.name_prefix}-subnet-group" }
  )
}

# Create KMS CMK key if var.kms_key_id is null

#module "kms" {
#  count = local.create_kms_key == true ? 1 : 0

 # source = "/Users/michaelli/Documents/osl-gitlab/shared-terraform-modules/kms"

  #description = "KMS for redis ${var.name_prefix}"
  #alias       = length(var.kms_key_alias) > 0 ? var.kms_key_alias : "${var.name_prefix}-redis-key"
  #name        = length(var.kms_key_alias) > 0 ? var.kms_key_alias : "${var.name_prefix}-redis-key"

  #kms_key_administrator_principals = [
 #   "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
 # ]

  #kms_key_service_principals = [
  #  "elasticache.amazonaws.com"
 # ]
#
 # tags = var.tags
#}
