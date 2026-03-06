include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region
  azs        = ["ap-northeast-1a", "ap-northeast-1c", "ap-northeast-1d"]
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/ec2?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-devops01" = [
        "subnet-00000000000000000",
        "subnet-00000000000000001",
        "subnet-00000000000000002",
      ]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../../security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      monitoring = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix = "${local.env}-ops"

  common_ami                    = "ami-0aec5ae807cea9ce0"  # 请替换为实际的 AMI ID
  common_instance_type          = "t3.medium"
  common_key_name               = "terraform-test"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.monitoring.id]

  common_tags = {
    Service = "cloudwalker-hids"
    Layer   = "devops"
  }

  instances = {
    "cloudwalker-hids01" = {
      availability_zone = local.azs[0]
      subnet_id         = dependency.network.outputs.private_subnets["private-devops01"][0]
      tags = {
        Name = "${local.env}-ops-cloudwalker-hids01"
      }
    }
  }
}

