include "root" {
  path = find_in_parent_folders()
}

locals {
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region

  # Ubuntu (amd64) - ap-northeast-1
  instance_ami = "ami-0aec5ae807cea9ce0"

  azs = ["ap-northeast-1a", "ap-northeast-1c", "ap-northeast-1d"]

  starrocks_hostnames = [
    "aws-bd-starrocks-node-1",
    "aws-bd-starrocks-node-2",
    "aws-bd-starrocks-node-3",
  ]
}

terraform {
  # Use local path so runner always uses the latest module code in this repo
  # (avoid outdated remote tags causing init failures, e.g. prevent_destroy dynamic lifecycle)
  source = "${get_repo_root()}/shared-terraform-modules/ec2"
}

dependency "network" {
  config_path  = "../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-bigdata" = [
        "subnet-00000000000000000",
        "subnet-00000000000000001",
        "subnet-00000000000000002",
      ]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      starrocks = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix      = ""
  common_key_name  = "terraform-test"
  common_ami       = local.instance_ami
  common_instance_type          = "t3.medium"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.starrocks.id]

  common_tags = {
    Service = "starrocks"
    Layer   = "bigdata"
  }

  common_user_data = <<-EOF
    #!/usr/bin/env bash
    set -euo pipefail

    groupadd -f ansible
    id ansible >/dev/null 2>&1 || useradd -m -s /bin/bash -g ansible ansible

    echo "ansible ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/ansible
    chmod 0640 /etc/sudoers.d/ansible

    if [ -f /home/ubuntu/.ssh/authorized_keys ]; then
      install -d -m 0700 -o ansible -g ansible /home/ansible/.ssh
      cp /home/ubuntu/.ssh/authorized_keys /home/ansible/.ssh/authorized_keys
      chown ansible:ansible /home/ansible/.ssh/authorized_keys
      chmod 0600 /home/ansible/.ssh/authorized_keys
    fi
  EOF

  instances = {
    for idx, hn in local.starrocks_hostnames : hn => {
      ami               = local.instance_ami
      instance_type     = "t3.medium"
      root_block_device = [
        {
          volume_type = "gp3"
          volume_size = 100
          encrypted   = true
        }
      ]
      availability_zone = local.azs[idx % length(local.azs)]
      subnet_id         = dependency.network.outputs.private_subnets["private-bigdata"][idx % length(local.azs)]
      tags = {
        Name = hn
      }
    }
  }
}

