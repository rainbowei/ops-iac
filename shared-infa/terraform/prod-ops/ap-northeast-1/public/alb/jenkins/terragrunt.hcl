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
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/alb_internal?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      private-devops01 = ["subnet-mock-1a", "subnet-mock-1c", "subnet-mock-1d"]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../../security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      alb_internal = { id = "sg-mock" }
    }
  }
}

dependency "jenkins" {
  config_path  = "../../../devops-01/ec2/jenkins"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    id = "i-mock"
  }
}

inputs = {
  name = "${local.env}-ops-jenkins-alb"

  vpc_id             = dependency.network.outputs.vpc_id
  subnet_ids         = dependency.network.outputs.private_subnets["private-devops01"]
  security_group_ids = [dependency.security_groups.outputs.security_groups.alb_internal.id]

  listener_port     = 80
  listener_protocol = "HTTP"

  # Jenkins 默认端口
  target_port       = 8080
  target_protocol   = "HTTP"
  target_type       = "instance"
  targets           = [dependency.jenkins.outputs.id]

  # Jenkins 根路径可能 403，health check 用 /login 更稳
  health_check_path = "/login"

  tags = merge(
    local.account_vars.locals.common_tags,
    {
      Name    = "${local.env}-ops-jenkins-alb"
      Service = "jenkins"
      Layer   = "public"
    }
  )
}

