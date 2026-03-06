variable "name_prefix" {
  description = "Name prefix for created IAM resources"
  type        = string
}

variable "role_name" {
  description = "IAM role name (optional). If null, derived from name_prefix."
  type        = string
  default     = null
}

variable "instance_profile_name" {
  description = "IAM instance profile name (optional). If null, derived from name_prefix."
  type        = string
  default     = null
}

variable "policy_name" {
  description = "Inline customer-managed policy name (optional). If null, derived from name_prefix."
  type        = string
  default     = null
}

variable "policy_json" {
  description = "Customer-managed policy JSON to attach to role. If null, module will not create a policy."
  type        = string
  default     = null
}

variable "managed_policy_arns" {
  description = "List of AWS managed policy ARNs to attach to the role."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags to apply to IAM resources."
  type        = map(string)
  default     = {}
}

