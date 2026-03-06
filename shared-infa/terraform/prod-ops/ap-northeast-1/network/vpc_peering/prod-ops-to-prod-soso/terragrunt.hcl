include "root" {
  path = find_in_parent_folders()
}

locals {
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
}

terraform {
  # Use local module path to avoid missing module in older tf_modules_version tags
  source = "${get_terragrunt_dir()}/../../../../../../../shared-terraform-modules/vpc_peering"
}

dependency "vpc_ops" {
  config_path  = "../../vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)
}

# Cross-environment dependency (same AWS account)
dependency "vpc_soso" {
  config_path  = "../../../../../prod-soso/ap-northeast-1/network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)
}

inputs = {
  requester_vpc_id = dependency.vpc_ops.outputs.vpc_id
  accepter_vpc_id  = dependency.vpc_soso.outputs.vpc_id

  auto_accept = true

  requester_allow_remote_vpc_dns_resolution = true
  accepter_allow_remote_vpc_dns_resolution  = true

  tags = {
    Name      = "prod-ops-to-prod-soso"
    ManagedBy = "Terraform"
  }
}

