#------------------------------------------------------------------------------
# VPC
#------------------------------------------------------------------------------
output "vpc_id" {
  description = "The ID of the VPC"
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "The CIDR block of the VPC"
  value       = aws_vpc.this.cidr_block
}

output "availability_zones" {
  description = "List of availability zones used by subnets"
  value       = toset(local.availability_zones)
}

#------------------------------------------------------------------------------
# AWS Subnets - Public
#------------------------------------------------------------------------------
output "public_subnet_ids" {
  value = flatten([
    for az, az_config in var.availability_zones : [
      for subnet_name, subnet_config in az_config.subnets : aws_subnet.subnets["${az}#${subnet_name}"].id
      if lookup(subnet_config, "is_public", false) == true
    ]
  ])
  description = "List of public subnet IDs where 'is_public' is set to true."
}

output "public_subnets_ids_full" {
  description = "Map of public subnet IDs grouped by availability zone where 'is_public' is set to true."
  value = {
    for subnet_name in toset([for subnet_key, subnet in local.subnets_info : subnet.subnet_name if lookup(subnet, "is_public", false) == true]) :
    subnet_name => {
      for subnet_key_2, subnet_2 in local.subnets_info :
      subnet_2.az_name => aws_subnet.subnets[subnet_key_2].id if subnet_2.subnet_name == subnet_name && lookup(subnet_2, "is_public", false) == true
    }
  }
}

#------------------------------------------------------------------------------
# AWS Subnets - Private
#------------------------------------------------------------------------------
output "private_subnets_ids" {
  description = "List with the Private Subnets IDs"
  value = flatten([
    for az, az_config in var.availability_zones : [
      for subnet_name, subnet_config in az_config.subnets : aws_subnet.subnets["${az}#${subnet_name}"].id
      if lookup(subnet_config, "is_public", false) == false
    ]
  ])
}

output "all_route_table_ids" {
  description = "ID of the Route Table used on Private networks"
  value       = toset([for k, v in aws_route_table.route_tables : v.id])
}

output "private_subnets" {
  description = "Map with the Private Subnets IDs grouped by private subnete name"
  value = {
    for subnet_key, subnet in local.subnets_info :
    (subnet.subnet_name) => aws_subnet.subnets[subnet_key].id...
    if lookup(subnet, "is_public", false) == false
  }
}

output "public_subnets" {
  description = "Map with the Private Subnets IDs grouped by private subnete name"
  value = {
    for subnet_key, subnet in local.subnets_info :
    (subnet.subnet_name) => aws_subnet.subnets[subnet_key].id...
    if lookup(subnet, "is_public", false) == true
  }
}

output "private_subnets_full" {
  description = "Map with the Private Subnets IDs grouped by private subnete name and availability zones"
  value = {
    for subnet_name in toset([for subnet_key, subnet in local.subnets_info : subnet.subnet_name if lookup(subnet, "is_public", false) == false]) :
    subnet_name => {
      for subnet_key_2, subnet_2 in local.subnets_info :
      subnet_2.az_name => aws_subnet.subnets[subnet_key_2].id if subnet_2.subnet_name == subnet_name && lookup(subnet_2, "is_public", false) == false
    }
  }
}

output "public_subnet_cidr_blocks" {
  description = "CIDR blocks for the public subnets"
  value = [
    for subnet in local.subnets_info :
    subnet.cidr if lookup(subnet, "is_public", false) == true
  ]
}

output "public_subnet_cidr_blocks_full" {
  description = "Map with the Private Subnets IDs grouped by private subnete name and availability zones"
  value = {
    for subnet_name in toset([for subnet_key, subnet in local.subnets_info : subnet.subnet_name if lookup(subnet, "is_public", false) == true]) :
    subnet_name => {
      for subnet_key_2, subnet_2 in local.subnets_info :
      subnet_2.az_name => subnet_2.cidr if subnet_2.subnet_name == subnet_name && lookup(subnet_2, "is_public", false) == true
    }
  }
}

output "private_subnet_cidr_blocks" {
  description = "Subnet CIDR blocks for the private subnets"
  value = [
    for subnet in local.subnets_info :
    subnet.cidr if lookup(subnet, "is_public", false) == false
  ]
}

output "private_subnet_cidr_blocks_group" {
  description = "Map with the Private Subnets CIDR blocks grouped by private subnet name"
  value = {
    for subnet_key, subnet in local.subnets_info :
    (subnet.subnet_name) => subnet.cidr...
    if lookup(subnet, "is_public", false) == false
  }
}

output "public_subnet_cidr_blocks_group" {
  description = "Map with the Private Subnets CIDR blocks grouped by private subnet name"
  value = {
    for subnet_key, subnet in local.subnets_info :
    (subnet.subnet_name) => subnet.cidr...
    if lookup(subnet, "is_public", false) == true
  }
}

output "private_subnet_cidr_blocks_full" {
  description = "Map with the Private Subnets IDs grouped by private subnete name and availability zones"
  value = {
    for subnet_name in toset([for subnet_key, subnet in local.subnets_info : subnet.subnet_name if lookup(subnet, "is_public", false) == false]) :
    subnet_name => {
      for subnet_key_2, subnet_2 in local.subnets_info :
      subnet_2.az_name => subnet_2.cidr if subnet_2.subnet_name == subnet_name && lookup(subnet_2, "is_public", false) == false
    }
  }
}

output "all_route_table_ids_full" {
  description = "Route Table IDs for private VPC"
  value = {
    for subnet_name in toset([for subnet_key, subnet in local.subnets_info : subnet.subnet_name]) :
    subnet_name => merge({
      for subnet_key_2, subnet_2 in local.subnets_info :
      subnet_2.az_name => var.use_shared_route_table ? aws_route_table.route_tables[subnet_name].id : aws_route_table.route_tables[subnet_key_2].id if subnet_2.subnet_name == subnet_name
    }, var.use_shared_route_table ? { "shared" = aws_route_table.route_tables[subnet_name].id } : {})
  }
}

#------------------------------------------------------------------------------
# Internet Gateway
#------------------------------------------------------------------------------
output "igw_id" {
  description = "The ID of the Internet Gateway"
  value       = var.create_igw ? aws_internet_gateway.this[0].id : null
}

output "igw_arn" {
  description = "The ARN of the Internet Gateway"
  value       = var.create_igw ? aws_internet_gateway.this[0].arn : null
}

#------------------------------------------------------------------------------
# Route Tables
#------------------------------------------------------------------------------
output "private_route_table_ids" {
  description = "Route Table IDs for private subnets"
  value = {
    for subnet_name in toset([for subnet_key, subnet in local.subnets_info : subnet.subnet_name if lookup(subnet, "is_public", false) == false]) :
    subnet_name => aws_route_table.route_tables[subnet_name].id
  }
}
