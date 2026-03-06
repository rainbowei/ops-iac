include "root" {
  path = find_in_parent_folders()
}

locals {
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

terraform {
  # Use local module path to avoid missing module in older tf_modules_version tags
  source = "${get_terragrunt_dir()}/../../../../../../../shared-terraform-modules/route_table_routes"
}

dependency "peering" {
  config_path  = "../../vpc_peering/prod-ops-to-prod-soso"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)
}

dependency "vpc_ops" {
  config_path  = "../../vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)
}

dependency "vpc_soso" {
  config_path  = "../../../../../prod-soso/ap-northeast-1/network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)
}

inputs = {
  # Add route to ALL route tables in prod-ops VPC to reach prod-soso CIDR
  route_table_ids            = tolist(dependency.vpc_ops.outputs.all_route_table_ids)
  destination_cidr_block     = dependency.vpc_soso.outputs.vpc_cidr_block
  vpc_peering_connection_id  = dependency.peering.outputs.vpc_peering_connection_id
}

