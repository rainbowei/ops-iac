terraform {

}

locals {
  availability_zones = sort(keys(var.availability_zones))

  subnet_name_list = toset(distinct(flatten([for az_config in var.availability_zones : keys(az_config.subnets)])))

  subnets_info = {
    for subnet in flatten([
      for az_name, az_data in var.availability_zones : [
        for subnet_name, subnet_data in az_data.subnets : {
          az_name     = az_name
          az_suffix   = element(split("-", az_name), length(split("-", az_name)) - 1)
          subnet_name = subnet_name
          cidr        = subnet_data.cidr
          routes      = subnet_data.routes
          tags        = subnet_data.tags
          is_public   = subnet_data.is_public
        }
      ]
    ]) : "${subnet.az_name}#${subnet.subnet_name}" => subnet
  }

  flattened_routes = flatten(
    var.use_shared_route_table
    ? [
      for az_name, az_config in var.availability_zones : [
        for subnet_name, subnet_config in az_config.subnets : [
          for index, route in lookup(var.shared_routes, subnet_name, []) : {
            key        = "shared-${subnet_name}-${index}"
            route      = route
            subnet_key = subnet_name
            az_name    = az_name
          }
        ]
      ]
    ]
    : [
      for az_name, az_config in var.availability_zones : [
        for subnet_name, subnet_config in az_config.subnets : [
          for index, route in subnet_config.routes : {
            key        = "${az_name}-${subnet_name}-${index}"
            route      = route
            subnet_key = "${az_name}#${subnet_name}"
            az_name    = az_name
          }
        ]
      ]
    ]
  )

}

# AWS Virtual Private Network
resource "aws_vpc" "this" {
  #checkov:skip=CKV2_AWS_11: We may not always want vpc flow logs (test environments).
  #checkov:skip=CKV2_AWS_12: We have a default security group which blocks all traffic.
  cidr_block           = var.vpc_cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = merge(
    var.tags,
    { Name = "${var.name_prefix}-vpc" }
  )
}

# Internet Gateway (for public subnets and EIP)
resource "aws_internet_gateway" "this" {
  count = var.create_igw ? 1 : 0

  vpc_id = aws_vpc.this.id

  tags = merge(
    var.tags,
    { Name = "${var.name_prefix}-igw" }
  )
}

# Default route to IGW for public subnets
resource "aws_route" "public_internet_gateway" {
  for_each = var.create_igw ? toset([
    for subnet_name in local.subnet_name_list : subnet_name
    if anytrue([for k, v in local.subnets_info : v.is_public if v.subnet_name == subnet_name])
  ]) : toset([])

  route_table_id         = aws_route_table.route_tables[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_subnet" "subnets" {
  for_each = local.subnets_info

  vpc_id            = aws_vpc.this.id
  cidr_block        = each.value.cidr
  availability_zone = each.value.az_name

  tags = merge(
    var.tags,
    each.value.tags,
    { Name = "${var.name_prefix}-${each.value.subnet_name}-${each.value.az_suffix}-subnet" }
  )
}

resource "aws_route_table" "route_tables" {
  for_each = var.use_shared_route_table ? local.subnet_name_list : toset(keys(local.subnets_info))

  vpc_id = aws_vpc.this.id

  tags = merge(
    var.tags,
    var.use_shared_route_table ? { Name = "${var.name_prefix}-${each.key}-shared-rt" } : { Name = "${var.name_prefix}-${local.subnets_info[each.key].subnet_name}-${local.subnets_info[each.key].az_suffix}-rt" }
  )
}

resource "aws_route" "routes" {
  for_each = { for route_info in local.flattened_routes : route_info.key => route_info }

  # 根据是否使用共享路由表选择正确的 route_table_id
  route_table_id = aws_route_table.route_tables[each.value.subnet_key].id

  destination_cidr_block    = each.value.route.cidr_block
  carrier_gateway_id        = lookup(each.value.route, "carrier_gateway_id", null)
  core_network_arn          = lookup(each.value.route, "core_network_arn", null)
  egress_only_gateway_id    = lookup(each.value.route, "egress_only_gateway_id", null)
  gateway_id                = lookup(each.value.route, "gateway_id", null)
  local_gateway_id          = lookup(each.value.route, "local_gateway_id", null)
  nat_gateway_id            = lookup(each.value.route, "nat_gateway_id", null)
  network_interface_id      = lookup(each.value.route, "network_interface_id", null)
  transit_gateway_id        = lookup(each.value.route, "transit_gateway_id", null)
  vpc_endpoint_id           = lookup(each.value.route, "vpc_endpoint_id", null)
  vpc_peering_connection_id = lookup(each.value.route, "vpc_peering_connection_id", null)
}

resource "aws_route_table_association" "route_table_associations" {
  for_each = local.subnets_info

  subnet_id      = aws_subnet.subnets[each.key].id
  route_table_id = var.use_shared_route_table ? aws_route_table.route_tables[split("#", each.key)[1]].id : aws_route_table.route_tables[each.key].id
}
