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
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/route53_private_zone?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
  }
}

inputs = {
  # TODO: 这里填你们想要的内网域名 zone（必须是一个“域名”，不是随便字符串）
  # 示例：ops.internal / corp.internal / ops.prod.internal
  zone_name = "ops.internal"

  vpc_id = dependency.network.outputs.vpc_id

  tags = merge(
    local.account_vars.locals.common_tags,
    {
      Name    = "${local.env}-ops-private-zone"
      Service = "route53"
      Layer   = "public"
    }
  )
}

