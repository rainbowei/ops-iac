variable "name" {
  description = "Name of the ALB (will be used as resource name)."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for the target group."
  type        = string
}

variable "subnet_ids" {
  description = "Subnet IDs to attach the ALB to (must be in at least 2 AZs)."
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security group IDs to attach to the ALB."
  type        = list(string)
  default     = []
}

variable "listener_port" {
  description = "ALB listener port."
  type        = number
  default     = 80
}

variable "listener_protocol" {
  description = "ALB listener protocol."
  type        = string
  default     = "HTTP"
}

variable "target_port" {
  description = "Target group port (Jumpserver typically 80)."
  type        = number
  default     = 80
}

variable "target_protocol" {
  description = "Target group protocol."
  type        = string
  default     = "HTTP"
}

variable "target_type" {
  description = "Target type. Use 'instance' for EC2 instance IDs, or 'ip' for IPs."
  type        = string
  default     = "instance"
}

variable "targets" {
  description = "Targets to register in the target group. For target_type=instance, use instance IDs; for ip, use IP strings."
  type        = list(string)
  default     = []
}

variable "health_check_path" {
  description = "Health check path."
  type        = string
  default     = "/"
}

variable "tags" {
  description = "Tags to apply."
  type        = map(string)
  default     = {}
}

