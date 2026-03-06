variable "name_prefix" {
  description = "Redis name prefix"
  type        = string
}

variable "type" {
  default     = "cache.t3.micro"
  type        = string
  description = "Cache type, https://docs.aws.amazon.com/AmazonElastiCache/latest/red-ug/CacheNodes.SupportedTypes.html"
}

variable "subnet_ids" {
  type        = list(string)
  description = "List of VPC Subnet IDs for the cache subnet group"
}

variable "engine_version" {
  default     = "6.x"
  type        = string
  description = "Version number of the cache engine to be used."
}

variable "port" {
  default     = 6379
  type        = number
  description = "The port number on which each of the cache nodes will accept connections."
}

variable "snapshot_retention_limit" {
  default     = 0
  type        = string
  description = "Number of days for which ElastiCache will retain automatic cache cluster snapshots before deleting them"
}

variable "parameters" {
  default = []
  type = list(object({
    name  = string
    value = string
  }))
  description = "A list of Redis parameters to apply. Note that parameters may differ from one Redis family to another"
}

variable "family" {
  default     = "redis6.x"
  type        = string
  description = "Redis family"
}

variable "security_group_ids" {
  type        = list(string)
  description = "List of security group ids to attach to elasticache clusters"
}

variable "number_cache_clusters" {
  default     = 1
  type        = number
  description = "Number of cache clusters (primary and replicas) this replication group will have. Only used when cluster_mode_enabled is false."
}

variable "cluster_mode_enabled" {
  default     = false
  type        = bool
  description = "Enable cluster mode (sharding). When true, use num_node_groups and replicas_per_node_group instead of number_cache_clusters."
}

variable "num_node_groups" {
  default     = 1
  type        = number
  description = "Number of node groups (shards) for this Redis replication group. Only used when cluster_mode_enabled is true."
}

variable "replicas_per_node_group" {
  default     = 0
  type        = number
  description = "Number of replica nodes in each node group. Only used when cluster_mode_enabled is true."
}

variable "auto_minor_version_upgrade" {
  default     = true
  type        = bool
  description = "Specifies whether minor version engine upgrades will be applied automatically to the underlying Cache Cluster instances during the maintenance window."
}

variable "kms_key_id" {
  default     = ""
  type        = string
  description = "Existing KMS Key ID for ElastiCache encryption at rest, if is not declared the module will create it's own KMS Key."
}
variable "password" {
  default     = ""
  type        = string
  description = "redis password"
}
variable "kms_key_alias" {
  default     = ""
  type        = string
  description = "Key Alias name for the kms key to be created."
}

variable "tags" {
  default     = {}
  type        = map(string)
  description = "Tags for Redis and related resources."
}
