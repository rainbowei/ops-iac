include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/nat_gateway?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    public_subnets = {
      "public-alb" = ["subnet-mock-1a", "subnet-mock-1c", "subnet-mock-1d"]
    }
    private_route_table_ids = {
      "private-devops01" = "rtb-mock-devops01"
      "private-devops02" = "rtb-mock-devops02"
    }
  }
}

inputs = {
  name_prefix = "${local.env}-ops"

  # 在公有子网创建 NAT Gateway
  subnet_id = dependency.network.outputs.public_subnets["public-alb"][0]

  # 私有子网路由表 (添加到 NAT Gateway 的路由)
  private_route_table_ids = [
    dependency.network.outputs.private_route_table_ids["private-devops01"],
    dependency.network.outputs.private_route_table_ids["private-devops02"],
  ]

  tags = {
    Name    = "${local.env}-ops-nat-gateway"
    Service = "nat-gateway"
    Layer   = "network"
  }
}

