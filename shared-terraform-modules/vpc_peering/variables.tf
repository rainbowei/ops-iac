variable "requester_vpc_id" {
  description = "Requester VPC ID"
  type        = string
}

variable "accepter_vpc_id" {
  description = "Accepter VPC ID"
  type        = string
}

variable "auto_accept" {
  description = "Whether to auto-accept the peering connection (same account/region only)"
  type        = bool
  default     = true
}

variable "requester_allow_remote_vpc_dns_resolution" {
  description = "Enable DNS resolution from the requester VPC to the accepter VPC"
  type        = bool
  default     = true
}

variable "accepter_allow_remote_vpc_dns_resolution" {
  description = "Enable DNS resolution from the accepter VPC to the requester VPC"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags to apply"
  type        = map(string)
  default     = {}
}

