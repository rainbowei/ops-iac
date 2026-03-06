#------------------------------------------------------------------------------
# Required Variables
#------------------------------------------------------------------------------
variable "name_prefix" {
  type        = string
  description = "Name prefix for security groups"
}

variable "vpc_id" {
  type        = string
  description = "VPC ID where security groups will be created"
}

#------------------------------------------------------------------------------
# Optional Variables
#------------------------------------------------------------------------------
variable "security_group_rule_templates" {
  type = map(object({
    port            = number
    protocol        = optional(string, "tcp")
    cidr_blocks     = optional(list(string), [])
    prefix_list_ids = optional(list(string), [])
    security_groups = optional(list(string), [])
    self            = optional(bool, false)
    description     = optional(string, "")
  }))
  description = "Map of reusable security group rule templates"
  default     = {}
}

variable "security_groups" {
  type = map(object({
    description = optional(string, "Managed by Terraform")
    ingress = optional(map(object({
      port            = optional(number)
      from_port       = optional(number)
      to_port         = optional(number)
      protocol        = optional(string, "tcp")
      cidr_blocks     = optional(list(string), [])
      prefix_list_ids = optional(list(string), [])
      security_groups = optional(list(string), [])
      self            = optional(bool, false)
      description     = optional(string, "")
      template_name   = optional(string)
    })), {})
    egress = optional(map(object({
      port            = optional(number)
      from_port       = optional(number)
      to_port         = optional(number)
      protocol        = optional(string, "tcp")
      cidr_blocks     = optional(list(string), [])
      prefix_list_ids = optional(list(string), [])
      security_groups = optional(list(string), [])
      self            = optional(bool, false)
      description     = optional(string, "")
      template_name   = optional(string)
    })), {})
  }))
  description = "Map of security groups to create with their ingress and egress rules"
  default     = {}
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to all security groups"
  default     = {}
}

