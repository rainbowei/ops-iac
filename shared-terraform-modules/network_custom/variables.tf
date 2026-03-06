#------------------------------------------------------------------------------
# Misc
#------------------------------------------------------------------------------
variable "name_prefix" {
  type        = string
  description = "Name prefix for resources on AWS"
}

variable "tags" {
  description = "Tags to use for resources that support them."
  type        = map(any)
  default     = {}
}

#------------------------------------------------------------------------------
# AWS Virtual Private Network
#------------------------------------------------------------------------------
variable "vpc_cidr_block" {
  type        = string
  description = "VPC CIDR Block"
}

#------------------------------------------------------------------------------
# AWS Subnets
#------------------------------------------------------------------------------
variable "availability_zones" {
  type = map(
    object({
      subnets = optional(map(object({
        cidr      = string
        is_public = optional(bool, false)
        tags      = optional(map(string))
        routes = optional(list(object({
          cidr_block                = string
          carrier_gateway_id        = optional(string)
          core_network_arn          = optional(string)
          egress_only_gateway_id    = optional(string)
          gateway_id                = optional(string)
          local_gateway_id          = optional(string)
          nat_gateway_id            = optional(string)
          network_interface_id      = optional(string)
          transit_gateway_id        = optional(string)
          vpc_endpoint_id           = optional(string)
          vpc_peering_connection_id = optional(string)
        })), [])
      })), {})
    })
  )
  description = "The map of objects representing subnets CIDR information in AZ"
}

variable "shared_routes" {
  description = "When var.use_shared_route_table is true, subnets with the same name share a routing table and the same routing rules"
  type = map(list(object({
    cidr_block                = string
    carrier_gateway_id        = optional(string)
    core_network_arn          = optional(string)
    egress_only_gateway_id    = optional(string)
    gateway_id                = optional(string)
    local_gateway_id          = optional(string)
    nat_gateway_id            = optional(string)
    network_interface_id      = optional(string)
    transit_gateway_id        = optional(string)
    vpc_endpoint_id           = optional(string)
    vpc_peering_connection_id = optional(string)
  })))
  default = {}
}

variable "use_shared_route_table" {
  description = "If true, subnets with the same name in different AZs will share the same route table. Otherwise, each subnet will have its own route table."
  type        = bool
  default     = false
}

variable "create_igw" {
  description = "Whether to create an Internet Gateway for the VPC"
  type        = bool
  default     = true
}
