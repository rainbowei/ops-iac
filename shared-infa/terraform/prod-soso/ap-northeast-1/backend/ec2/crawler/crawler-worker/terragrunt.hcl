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

  # Instance configuration
  instance_count = 2
  azs            = ["ap-northeast-1a", "ap-northeast-1c", "ap-northeast-1d"]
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

dependency "crawler_master" {
  config_path  = "../crawler-master"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    private_ip = "172.20.4.49"
  }
}

inputs = {
  name_prefix = "${local.env}-soso"
  common_key_name = "terraform-test"

  # Common settings for all instances
  common_ami                    = "ami-0aec5ae807cea9ce0"  # 请替换为实际的 AMI ID
  common_instance_type          = "t3.medium"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.backend-app.id]
  common_user_data_base64 = base64gzip(templatefile("${get_terragrunt_dir()}/user_data.sh", {
    crawlab_compose_yaml_b64 = base64encode(templatefile("${get_terragrunt_dir()}/docker-compose.yaml", {
      crawler_master_private_ip = dependency.crawler_master.outputs.private_ip
    }))
  }))

  common_tags = {
    Service = "crawler"
    Layer   = "backend"
    Role    = "worker"
  }

  # Create 9 instances: prod-soso-backend-crawler-worker01 ~ prod-soso-backend-crawler-worker09
  instances = {
    for i in range(1, local.instance_count + 1) : "backend-crawler-worker${format("%02d", i)}" => {
      ami               = null  # Use common_ami
      instance_type     = null  # Use common_instance_type
      availability_zone = local.azs[(i - 1) % length(local.azs)]
      subnet_id         = dependency.network.outputs.private_subnets["private-backend"][(i - 1) % length(local.azs)]
      tags = {
        Name = "${local.env}-soso-backend-crawler-worker${format("%02d", i)}"
      }
    }
  }
}

