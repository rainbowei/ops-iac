variable "zone_id" {
  description = "Route53 hosted zone ID (private zone)."
  type        = string
}

variable "record_name" {
  description = "Record name (e.g., jumpserver.ops.internal)."
  type        = string
}

variable "target_dns_name" {
  description = "Alias target DNS name (e.g., ALB DNS name)."
  type        = string
}

variable "target_zone_id" {
  description = "Alias target hosted zone ID (e.g., ALB zone_id)."
  type        = string
}

variable "evaluate_target_health" {
  description = "Whether to evaluate target health for the alias."
  type        = bool
  default     = true
}

