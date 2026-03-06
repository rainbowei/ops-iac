variable "repositories" {
  description = "Map of ECR repositories to create."
  type = map(object({
    name                 = string
    image_tag_mutability = optional(string, "MUTABLE") # MUTABLE | IMMUTABLE
    scan_on_push         = optional(bool, true)
    force_delete         = optional(bool, false)

    encryption_type = optional(string, "AES256") # AES256 | KMS
    kms_key_arn     = optional(string)

    lifecycle_policy_json = optional(string) # JSON string for aws_ecr_lifecycle_policy
    tags                  = optional(map(string), {})
  }))
}

variable "tags" {
  description = "Common tags applied to all ECR repositories."
  type        = map(string)
  default     = {}
}

