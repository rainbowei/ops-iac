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
      terraform = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix = "${local.env}-ops"

  common_ami                    = "ami-0aec5ae807cea9ce0" # Ubuntu Server 24.04 LTS (ap-northeast-1)
  common_instance_type          = "t3.micro"
  common_key_name               = "terraform-test"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.terraform.id]

  common_tags = {
    Service = "terraform-runner"
    Layer   = "devops"
  }

  # Terraform / Terragrunt Runner 安装脚本 (Ubuntu 24.04)
  common_user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    exec > >(tee -a /var/log/user-data.log) 2>&1
    echo "[INFO] user-data start: $(date -Is)"

    apt-get update -y
    apt-get upgrade -y
    apt-get install -y curl wget unzip git jq ca-certificates

    # Install Terraform (pin version)
    TF_VERSION="1.8.5"
    cd /tmp
    wget -q "https://releases.hashicorp.com/terraform/$${TF_VERSION}/terraform_$${TF_VERSION}_linux_amd64.zip"
    unzip -o "terraform_$${TF_VERSION}_linux_amd64.zip"
    install -m 0755 terraform /usr/local/bin/terraform
    terraform version || true

    # Install Terragrunt (pin version; avoid GitHub API which may be blocked)
    TG_VERSION="0.60.1"
    wget -q -O /usr/local/bin/terragrunt "https://github.com/gruntwork-io/terragrunt/releases/download/v$${TG_VERSION}/terragrunt_linux_amd64"
    chmod +x /usr/local/bin/terragrunt
    terragrunt --version || true

    # Optional: AWS CLI (Ubuntu repo version)
    # AWS CLI: prefer Ubuntu repo, fallback to AWS CLI v2 official bundle
    if ! command -v aws >/dev/null 2>&1; then
      apt-get install -y awscli || true
    fi
    if ! command -v aws >/dev/null 2>&1; then
      cd /tmp
      curl -sSLo awscliv2.zip "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip"
      unzip -o awscliv2.zip
      ./aws/install --update
    fi
    aws --version || true

    # GitHub SSH over 443 (for private repo clone inside private subnet)
    # This avoids outbound 22 and removes interactive host key prompt.
    setup_github_ssh_443() {
      local home_dir="$1"
      mkdir -p "$${home_dir}/.ssh"
      chmod 700 "$${home_dir}/.ssh"

      cat >> "$${home_dir}/.ssh/config" <<'SSHCONF'
Host github.com
  HostName ssh.github.com
  Port 443
  User git
SSHCONF
      chmod 600 "$${home_dir}/.ssh/config"

      # Preload host key to avoid interactive prompt
      ssh-keyscan -p 443 ssh.github.com >> "$${home_dir}/.ssh/known_hosts" 2>/dev/null || true
      chmod 644 "$${home_dir}/.ssh/known_hosts" || true
    }

    # Ensure ssh-keyscan exists (openssh-client)
    apt-get install -y openssh-client || true

    setup_github_ssh_443 "/root"
    if id ubuntu >/dev/null 2>&1; then
      setup_github_ssh_443 "/home/ubuntu"
      chown -R ubuntu:ubuntu /home/ubuntu/.ssh || true
    fi

    echo "[INFO] user-data done: $(date -Is)"
  EOF

  instances = {
    "terraform-01" = {
      ami               = "ami-0aec5ae807cea9ce0" # Ubuntu Server 24.04 LTS (ap-northeast-1)
      availability_zone = local.azs[0]
      subnet_id         = dependency.network.outputs.private_subnets["private-devops01"][0]
      tags = {
        Name = "${local.env}-ops-terraform-01"
      }
    }
  }
}

