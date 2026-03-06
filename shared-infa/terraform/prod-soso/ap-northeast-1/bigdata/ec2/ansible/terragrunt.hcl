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

  # ec2 模块要求 instances[*].ami 必填（common_ami 不会自动生效）
  instance_ami = "ami-0aec5ae807cea9ce0" # Ubuntu (amd64) - please replace if needed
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
      bigdata-app = { id = "sg-mock" }
    }
  }
}

dependency "iam_ansible" {
  config_path  = "../../iam/ansible_instance_profile"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    instance_profile_name = "profile-mock"
  }
}

inputs = {
  name_prefix = "${local.env}-soso"
  common_key_name = "terraform-test"

  common_ami                    = local.instance_ami
  common_instance_type          = "t3.medium"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.bigdata-app.id]
  # Let AWS CLI use instance role credentials (no aws configure required)
  common_iam_instance_profile   = dependency.iam_ansible.outputs.instance_profile_name

  common_tags = {
    Service = "ansible"
    Layer   = "bigdata"
  }

  # Ansible 控制机也创建 ansible 用户（可直接 sudo -u ansible 跑 playbook）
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

    # Install Ansible + AWS deps (for dynamic inventory) on first boot.
    # NOTE: This runs only when the instance is newly created / user_data executed.
    export DEBIAN_FRONTEND=noninteractive

    wait_for_apt() {
      # Avoid "Could not get lock" races on first boot
      local i
      for i in $(seq 1 60); do
        if ! fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1 && \
           ! fuser /var/lib/apt/lists/lock >/dev/null 2>&1 && \
           ! fuser /var/cache/apt/archives/lock >/dev/null 2>&1; then
          return 0
        fi
        sleep 2
      done
      return 0
    }

    install_ansible() {
      if command -v ansible-playbook >/dev/null 2>&1; then
        return 0
      fi

      wait_for_apt
      apt-get update -y
      apt-get install -y ansible python3-pip

      # boto3/botocore/jmespath are commonly required for AWS inventory/plugins
      python3 -m pip install --no-cache-dir -U boto3 botocore jmespath
    }

    install_ansible || echo "[WARN] failed to install ansible or python deps; please check apt/pip/network"
  EOF

  instances = {
    "bigdata-ansible01" = {
      ami               = local.instance_ami
      availability_zone = local.azs[0]
      subnet_id         = dependency.network.outputs.private_subnets["private-bigdata"][0]
      tags = {
        Name = "${local.env}-soso-bigdata-ansible01"
      }
    }
  }
}

