include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))
  # Extract out  common variables for reuse
  env          = local.environment_vars.locals.environment_tags.environment
  project_name = local.account_vars.locals.common_tags.project
  region       = local.region_vars.locals.aws_region
  service_name = "redis-main"
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/redis?ref=${local.environment_vars.locals.tf_modules_version}"
}


dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id                     = "vpc-MOCK"
    vpc_cidr_block             = "172.20.0.0/16"
    private_subnet_cidr_blocks = ["172.20.8.0/23"]
    private_subnets = {
      "private-shared" = [
        "subnet-00000000000000000",
        "subnet-00000000000000000",
        "subnet-00000000000000000",
      ]
    }
  }
}

inputs = {
  name_prefix        = local.service_name
  family             = "redis7"
  engine_version     = "7.1"
  subnet_ids         = dependency.network.outputs.private_subnets["private-shared"]
  vpc_id             = dependency.network.outputs.vpc_id
  security_group_ids = []  # 请配置实际的安全组
  number_cache_clusters = 2
  password = "MySecurePassword123!"  # 请使用安全的密码管理方式

  tags = {
    Service = local.service_name
    Layer   = "shared"
  }
}

