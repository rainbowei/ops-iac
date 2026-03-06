variable "name_prefix" {
  description = "Name prefix for resources"
  type        = string
}

variable "subnet_id" {
  description = "The public subnet ID where NAT Gateway will be created"
  type        = string
}

variable "private_route_table_ids" {
  description = "List of private route table IDs to add NAT Gateway route"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}

