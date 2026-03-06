variable "route_table_ids" {
  description = "Route table IDs to add the route to"
  type        = list(string)
}

variable "destination_cidr_block" {
  description = "Destination CIDR block"
  type        = string
}

variable "vpc_peering_connection_id" {
  description = "VPC peering connection ID (pcx-*)"
  type        = string
}

