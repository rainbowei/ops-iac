include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  # Extract out common variables for reuse
  env          = local.environment_vars.locals.environment_tags.environment
  project_name = local.account_vars.locals.common_tags.project
  aws_region   = local.region_vars.locals.aws_region
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/ec2?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-backend" = [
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
      backend-app = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix = "${local.env}-soso"
  common_key_name = "terraform-test"
  common_user_data_base64 = base64gzip(templatefile("${get_terragrunt_dir()}/user_data.sh", {
    crawlab_compose_yaml_b64 = base64encode(file("${get_terragrunt_dir()}/docker-compose.yaml"))
  }))

  common_tags = {
    Service = "crawler"
    Layer   = "backend"
    Role    = "master"
  }

  # Create 1 instance: prod-soso-backend-crawler-master-01
  instances = {
    "backend-crawler-master-01" = {
      ami                    = "ami-0aec5ae807cea9ce0"  # 请替换为实际的 AMI ID
      instance_type          = "t3.medium"
      availability_zone      = "ap-northeast-1a"
      subnet_id              = dependency.network.outputs.private_subnets["private-backend"][0]
      vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.backend-app.id]
      tags = {
        Name = "${local.env}-soso-backend-crawler-master-01"
      }
    }
  }
}

