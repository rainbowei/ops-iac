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
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/network_custom?ref=${local.environment_vars.locals.tf_modules_version}"
}

inputs = {
  name_prefix = "prod-ops"

  vpc_cidr_block = "172.21.0.0/16"

  use_shared_route_table = true
  create_igw             = true  # 创建 Internet Gateway

  tags = {
    Name = "prod-ops-aws"
  }

  availability_zones = {
    "ap-northeast-1a" = {
      subnets = {
        # 公有子网 - ALB/NLB
        "public-alb" = {
          is_public = true
          cidr      = "172.21.0.0/23"
          tags = {
            Name = "prod-ops-public-alb-1a"
          }
        }

        # 运维服务层 01 - 监控/日志/Jumpserver
        "private-devops01" = {
          is_public = false
          cidr      = "172.21.4.0/23"
          tags = {
            Name = "prod-ops-private-devops01-1a"
          }
        }

        # 运维服务层 02 - Jumpserver/Jenkins
        "private-devops02" = {
          is_public = false
          cidr      = "172.21.8.0/23"
          tags = {
            Name = "prod-ops-private-devops02-1a"
          }
        }
      }
    },
    "ap-northeast-1c" = {
      subnets = {
        # 公有子网 - ALB/NLB
        "public-alb" = {
          is_public = true
          cidr      = "172.21.2.0/24"
          tags = {
            Name = "prod-ops-public-alb-1c"
          }
        }

        # 运维服务层 01
        "private-devops01" = {
          is_public = false
          cidr      = "172.21.6.0/24"
          tags = {
            Name = "prod-ops-private-devops01-1c"
          }
        }

        # 运维服务层 02
        "private-devops02" = {
          is_public = false
          cidr      = "172.21.10.0/24"
          tags = {
            Name = "prod-ops-private-devops02-1c"
          }
        }
      }
    },
    "ap-northeast-1d" = {
      subnets = {
        # 公有子网 - ALB/NLB
        "public-alb" = {
          is_public = true
          cidr      = "172.21.3.0/24"
          tags = {
            Name = "prod-ops-public-alb-1d"
          }
        }

        # 运维服务层 01
        "private-devops01" = {
          is_public = false
          cidr      = "172.21.7.0/24"
          tags = {
            Name = "prod-ops-private-devops01-1d"
          }
        }

        # 运维服务层 02
        "private-devops02" = {
          is_public = false
          cidr      = "172.21.11.0/24"
          tags = {
            Name = "prod-ops-private-devops02-1d"
          }
        }
      }
    }
  }
}

