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

  # EC2 模块要求 instances[*].ami 必填（当前模块版本如此），这里用同一个值复用
  instance_ami = "ami-0f65fc8c24ec8d2a1" # Ubuntu Server 24.04 LTS (ap-northeast-1)
}

terraform {
  # Use local path so runner always uses the latest module code in this repo (and includes extra EBS volume fixes)
  source = "${get_repo_root()}/shared-terraform-modules/ec2"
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
      jenkins = { id = "sg-mock" }
    }
  }
}

dependency "iam_jenkins" {
  config_path  = "../../iam/jenkins_instance_profile"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    instance_profile_name = "profile-mock"
  }
}

inputs = {
  name_prefix = "${local.env}-ops"
  

  common_ami                    = local.instance_ami
  common_instance_type          = "t3.large"
  common_key_name               = "terraform-test"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.jenkins.id]
  common_iam_instance_profile   = dependency.iam_jenkins.outputs.instance_profile_name

  common_tags = {
    Service = "jenkins"
    Layer   = "devops"
  }

  # Jenkins bootstrap script (kept in a separate file for readability/maintenance).
  # Use gzipped base64 user-data to avoid AWS EC2 16KB plain user_data limit.
  common_user_data_base64 = base64gzip(templatefile("${get_terragrunt_dir()}/user_data.sh", {
    maven_settings_xml_b64 = base64encode(file("${get_terragrunt_dir()}/settings.xml"))
  }))

  instances = {
    "jenkins-01" = {
      ami               = local.instance_ami
      instance_type     = "t3.large"
      availability_zone = local.azs[0]
      subnet_id         = dependency.network.outputs.private_subnets["private-devops01"][0]
      root_block_device = [
        {
          volume_size = 50
          volume_type = "gp3"
        }
      ]
      extra_ebs_volumes = {
        "data" = {
          device_name     = "/dev/sdf"
          volume_size     = 200
          volume_type     = "gp3"
          prevent_destroy = true
        }
      }
      tags = {
        Name = "${local.env}-ops-jenkins-01"
      }
    }
  }
}

