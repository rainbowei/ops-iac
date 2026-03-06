variable "zone_name" {
  description = "Private hosted zone name (e.g., ops.internal)."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID to associate with the private hosted zone."
  type        = string
}

variable "tags" {
  description = "Tags to apply."
  type        = map(string)
  default     = {}
}

