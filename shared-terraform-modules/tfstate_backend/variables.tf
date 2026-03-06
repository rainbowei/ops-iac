variable "bucket_name" {
  description = "S3 bucket name for Terraform remote state."
  type        = string
}

variable "dynamodb_table_name" {
  description = "DynamoDB table name for Terraform state locking."
  type        = string
  default     = "terraform-locks"
}

variable "create_dynamodb_table" {
  description = "Whether to create the DynamoDB lock table. Set to false if the table already exists."
  type        = bool
  default     = true
}

variable "kms_key_id" {
  description = "Optional KMS key id/arn for S3 bucket SSE-KMS. If null, AES256 is used."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Whether to allow deleting the state bucket even if it contains objects (NOT recommended for prod)."
  type        = bool
  default     = false
}

variable "noncurrent_version_expiration_days" {
  description = "Days to retain noncurrent object versions. Set to 0 to disable."
  type        = number
  default     = 90
}

variable "tags" {
  description = "Tags to apply to created resources."
  type        = map(string)
  default     = {}
}

