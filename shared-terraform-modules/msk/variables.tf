variable "name_prefix" {
  description = "MSK cluster name prefix"
  type        = string
}

variable "kafka_version" {
  description = "Kafka version"
  type        = string
  default     = "3.5.1"
}

variable "number_of_broker_nodes" {
  description = "The desired total number of broker nodes in the kafka cluster"
  type        = number
  default     = 3
}

variable "broker_instance_type" {
  description = "Kafka broker instance type"
  type        = string
  default     = "kafka.t3.small"
}

variable "ebs_volume_size" {
  description = "The size in GiB of the EBS volume for the data drive on each broker node"
  type        = number
  default     = 100
}

variable "subnet_ids" {
  description = "A list of subnet IDs where the MSK cluster will be deployed"
  type        = list(string)
}

variable "vpc_id" {
  description = "VPC ID where the MSK cluster will be deployed"
  type        = string
}

variable "security_group_ids" {
  description = "A list of security group IDs to associate with the MSK cluster"
  type        = list(string)
  default     = []
}

variable "client_broker_encryption" {
  description = "Encryption setting for data in transit between clients and brokers. Valid values: TLS, TLS_PLAINTEXT, PLAINTEXT"
  type        = string
  default     = "TLS"
}

variable "encryption_at_rest_kms_key_arn" {
  description = "ARN of the KMS key for encryption at rest. If not provided, AWS managed key will be used"
  type        = string
  default     = null
}

variable "enhanced_monitoring" {
  description = "Specify the desired enhanced MSK CloudWatch monitoring level. Valid values: DEFAULT, PER_BROKER, PER_TOPIC_PER_BROKER, or PER_TOPIC_PER_PARTITION"
  type        = string
  default     = "DEFAULT"
}

variable "cloudwatch_logs_enabled" {
  description = "Whether to enable CloudWatch logging"
  type        = bool
  default     = true
}

variable "cloudwatch_log_group" {
  description = "Name of the CloudWatch log group for MSK broker logs"
  type        = string
  default     = ""
}

variable "s3_logs_enabled" {
  description = "Whether to enable S3 logging"
  type        = bool
  default     = false
}

variable "s3_logs_bucket" {
  description = "S3 bucket name for MSK broker logs"
  type        = string
  default     = ""
}

variable "s3_logs_prefix" {
  description = "S3 key prefix for MSK broker logs"
  type        = string
  default     = "msk-logs"
}

variable "auto_create_topics_enable" {
  description = "Enable auto creation of topics"
  type        = bool
  default     = true
}

variable "default_replication_factor" {
  description = "Default replication factor for automatically created topics"
  type        = number
  default     = 3
}

variable "min_insync_replicas" {
  description = "Minimum number of replicas that must acknowledge a write"
  type        = number
  default     = 2
}

variable "num_partitions" {
  description = "Default number of partitions for auto-created topics"
  type        = number
  default     = 3
}

variable "log_retention_hours" {
  description = "The number of hours to keep a log file before deleting it"
  type        = number
  default     = 168
}

variable "tags" {
  description = "A map of tags to add to all resources"
  type        = map(string)
  default     = {}
}

