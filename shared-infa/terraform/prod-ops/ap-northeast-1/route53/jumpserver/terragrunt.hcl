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
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/route53_alias_record?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "private_zone" {
  config_path  = "../private_zone"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    zone_id   = "ZMOCK"
    zone_name = "ops.internal"
  }
}

dependency "jumpserver_alb" {
  config_path  = "../../public/alb/jumpserver"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    alb_dns_name = "internal-mock-alb.amazonaws.com"
    alb_zone_id  = "ZMOCK"
  }
}

inputs = {
  zone_id     = dependency.private_zone.outputs.zone_id
  record_name = "jumpserver.${dependency.private_zone.outputs.zone_name}"

  target_dns_name = dependency.jumpserver_alb.outputs.alb_dns_name
  target_zone_id  = dependency.jumpserver_alb.outputs.alb_zone_id
}

