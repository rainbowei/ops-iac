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
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id         = "vpc-MOCK"
    vpc_cidr_block = "172.20.0.0/16"
    private_subnet_cidr_blocks_group = {
      private-backend = ["172.20.4.0/23", "172.20.6.0/24", "172.20.7.0/24"]
      private-shared  = ["172.20.8.0/23", "172.20.10.0/24", "172.20.11.0/24"]
    }
    public_subnet_cidr_blocks_group = {
      public-alb = ["172.20.0.0/23", "172.20.2.0/24", "172.20.3.0/24"]
    }
  }
}

inputs = {
  name_prefix = "${local.env}-soso"
  vpc_id      = dependency.network.outputs.vpc_id
  
  security_group_rule_templates = {
    allow-https = {
      port        = 443
      cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
      description = "Allow HTTPS from VPC"
    }
    allow-https-internet = {
      port        = 443
      cidr_blocks = ["0.0.0.0/0"]
      description = "Allow HTTPS egress to Internet"
    }
    allow-http-internet = {
      port        = 80
      cidr_blocks = ["0.0.0.0/0"]
      description = "Allow HTTP egress to Internet"
    }
    allow-ssh-prod-ops = {
      port        = 22
      cidr_blocks = ["172.21.0.0/16"] # prod-ops VPC CIDR (via VPC peering)
      description = "Allow SSH from prod-ops (Jumpserver)"
    }
    allow-s3-prefix = {
      port            = 443
      prefix_list_ids = [local.s3_prefix_list_id]
      description     = "Allow S3 prefix list"
    }
  }

  security_groups = {
    # 后端服务安全组
    backend-app = {
      description = "Security group for backend application servers"
      ingress = {
        allow-ssh-from-prod-ops = {
          template_name = "allow-ssh-prod-ops"
        }
        allow-alb = {
          port        = 8080
          cidr_blocks = dependency.network.outputs.public_subnet_cidr_blocks_group["public-alb"]
          description = "Allow ALB to access backend apps"
        }
        allow-backend = {
          port        = 8080
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow internal backend communication"
        }
        allow-crawler-grpc = {
          port        = 9666
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow crawler workers to access crawler master gRPC"
        }
      }
      egress = {
        allow-rds = {
          port        = 5432
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-shared"]
          description = "Allow access to RDS"
        }
        allow-redis = {
          port        = 6379
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-shared"]
          description = "Allow access to Redis"
        }
        allow-https-internet = {
          template_name = "allow-https-internet"
        }
        allow-http-internet = {
          template_name = "allow-http-internet"
        }
      }
    }

    # RDS 安全组
    db = {
      description = "Security group for RDS databases"
      ingress = {
        allow-backend-postgres = {
          port        = 5432
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access PostgreSQL"
        }
        allow-backend-mysql = {
          port        = 3306
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access MySQL"
        }
      }
    }

    # Redis 安全组
    redis = {
      description = "Security group for Redis"
      ingress = {
        allow-backend = {
          port        = 6379
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access Redis"
        }
      }
    }

    # Kafka 安全组
    kafka = {
      description = "Security group for Kafka/MSK"
      ingress = {
        allow-backend = {
          port        = 9092
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access Kafka"
        }
        allow-backend-tls = {
          port        = 9094
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access Kafka TLS"
        }
      }
    }
  }
}

