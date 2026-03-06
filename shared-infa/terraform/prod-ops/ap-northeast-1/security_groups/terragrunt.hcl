include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  # Extract out common variables for reuse
  env               = local.environment_vars.locals.environment_tags.environment
  project_name      = local.account_vars.locals.common_tags.project
  aws_region        = local.region_vars.locals.aws_region
  aws_account_id    = local.account_vars.locals.aws_account_id
  s3_prefix_list_id = local.region_vars.locals.s3_prefix_list_id
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/security_groups?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id         = "vpc-MOCK"
    vpc_cidr_block = "172.21.0.0/16"
    private_subnet_cidr_blocks_group = {
      private-devops01 = ["172.21.4.0/23", "172.21.6.0/24", "172.21.7.0/24"]
      private-devops02 = ["172.21.8.0/23", "172.21.10.0/24", "172.21.11.0/24"]
    }
    public_subnet_cidr_blocks_group = {
      public-alb = ["172.21.0.0/23", "172.21.2.0/24", "172.21.3.0/24"]
    }
  }
}

inputs = {
  name_prefix = "${local.env}-ops"
  vpc_id      = dependency.network.outputs.vpc_id
  
  security_group_rule_templates = {
    allow-https = {
      port        = 443
      cidr_blocks = ["0.0.0.0/0"]
      description = "Allow HTTPS egress to Internet"
    }
    allow-http = {
      port        = 80
      cidr_blocks = ["0.0.0.0/0"]
      description = "Allow HTTP egress to Internet"
    }
    allow-http-vpc = {
      port        = 80
      cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
      description = "Allow HTTP from VPC"
    }
    allow-ssh-vpc = {
      port        = 22
      cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
      description = "Allow SSH from VPC"
    }
    allow-s3-prefix = {
      port            = 443
      prefix_list_ids = [local.s3_prefix_list_id]
      description     = "Allow S3 prefix list"
    }
  }

  security_groups = {
    # 监控服务安全组 (Prometheus/Grafana/n9e)
    monitoring = {
      description = "Security group for monitoring services"
      ingress = {
        allow-alb = {
          port        = 443
          cidr_blocks = dependency.network.outputs.public_subnet_cidr_blocks_group["public-alb"]
          description = "Allow ALB to access monitoring services"
        }
        allow-prometheus = {
          port        = 9090
          cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
          description = "Allow Prometheus access"
        }
        allow-grafana = {
          port        = 3000
          cidr_blocks = dependency.network.outputs.public_subnet_cidr_blocks_group["public-alb"]
          description = "Allow Grafana access from ALB"
        }
      }
      egress = {
        allow-https = {
          template_name = "allow-https"
        }
        # 允许访问业务 VPC 进行监控数据采集
        allow-soso-vpc = {
          port        = 9100
          cidr_blocks = ["172.20.0.0/16"]
          description = "Allow node exporter scraping from prod-soso VPC"
        }
      }
    }

    # Jumpserver 安全组
    jumpserver = {
      description = "Security group for Jumpserver"
      ingress = {
        allow-alb = {
          port        = 80
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-devops01"]
          description = "Allow internal ALB (in private-devops01 subnets) to access Jumpserver"
        }
      }
      egress = {
        allow-ssh-soso = {
          port        = 22
          cidr_blocks = ["172.20.0.0/16"]
          description = "Allow SSH to prod-soso VPC"
        }
        allow-ssh-ops = {
          port        = 22
          cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
          description = "Allow SSH within ops VPC"
        }
        allow-https = {
          template_name = "allow-https"
        }
        allow-http = {
          template_name = "allow-http"
        }
      }
    }

    # Jenkins 安全组
    jenkins = {
      description = "Security group for Jenkins"
      ingress = {
        allow-alb = {
          port        = 8080
          cidr_blocks = dependency.network.outputs.public_subnet_cidr_blocks_group["public-alb"]
          description = "Allow ALB to access Jenkins"
        }
        allow-internal-alb = {
          port        = 8080
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-devops01"]
          description = "Allow internal ALB (in private-devops01 subnets) to access Jenkins"
        }
        allow-ssh-from-jumpserver = {
          port        = 22
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-devops01"]
          description = "Allow SSH from Jumpserver subnet (private-devops01)"
        }
      }
      egress = {
        allow-https = {
          template_name = "allow-https"
        }
        allow-http = {
          template_name = "allow-http"
        }
        allow-s3 = {
          template_name = "allow-s3-prefix"
        }
      }
    }

    # Internal ALB 安全组（用于暴露 Jumpserver Web 到内网）
    alb_internal = {
      description = "Security group for internal ALB"
      ingress = {
        allow-http = {
          template_name = "allow-http-vpc"
        }
      }
      egress = {
        allow-http-to-vpc = {
          port        = 80
          cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
          description = "Allow ALB to reach targets in VPC on HTTP"
        }
        allow-jenkins-to-vpc = {
          port        = 8080
          cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
          description = "Allow ALB to reach Jenkins targets in VPC on 8080"
        }
      }
    }

    # Terraform Runner 安全组（执行 terragrunt/terraform 的主机）
    terraform = {
      description = "Security group for Terraform runner host"
      ingress = {
        allow-ssh = {
          template_name = "allow-ssh-vpc"
        }
      }
      egress = {
        allow-https = {
          template_name = "allow-https"
        }
        allow-http = {
          template_name = "allow-http"
        }
        allow-s3 = {
          template_name = "allow-s3-prefix"
        }
      }
    }

    # 云枢（yunshu）安全组：要求出网 0.0.0.0/0 全端口
    yunshu = {
      description = "Security group for Yunshu"
      ingress = {
        allow-ssh = {
          template_name = "allow-ssh-vpc"
        }
      }
      egress = {
        allow-all = {
          from_port   = 0
          to_port     = 0
          protocol    = "-1"
          cidr_blocks = ["0.0.0.0/0"]
          description = "Allow all egress to Internet"
        }
      }
    }
  }
}

