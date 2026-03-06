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
  name_prefix = "prod-soso"

  vpc_cidr_block = "172.20.0.0/16"

  use_shared_route_table = true
  tags = {
    Name = "prod-soso-aws"
  }

  availability_zones = {
    "ap-northeast-1a" = {
      subnets = {
        # 公有子网 - ALB/NLB/NAT GW
        "public-alb" = {
          is_public = true
          cidr      = "172.20.0.0/23"
          tags = {
            Name = "prod-soso-public-alb-1a"
          }
        }

        # 后端业务层
        "private-backend" = {
          is_public = false
          cidr      = "172.20.4.0/23"
          tags = {
            Name = "prod-soso-private-backend-1a"
          }
        }

        # 共享服务层 - RDS/Redis
        "private-shared" = {
          is_public = false
          cidr      = "172.20.8.0/23"
          tags = {
            Name = "prod-soso-private-shared-1a"
          }
        }

        # 大数据业务层
        "private-bigdata" = {
          is_public = false
          cidr      = "172.20.12.0/23"
          tags = {
            Name = "prod-soso-private-bigdata-1a"
          }
        }

        # EKS Node 层 01
        "private-eks-node01" = {
          is_public = false
          cidr      = "172.20.16.0/23"
          tags = {
            Name = "prod-soso-private-eks-node01-1a"
          }
        }

        # EKS Node 层 02
        "private-eks-node02" = {
          is_public = false
          cidr      = "172.20.20.0/23"
          tags = {
            Name = "prod-soso-private-eks-node02-1a"
          }
        }

        # EKS Pod 层 01 (大网段)
        "private-eks-pod01" = {
          is_public = false
          cidr      = "172.20.32.0/19"
          tags = {
            Name = "prod-soso-private-eks-pod01-1a"
          }
        }

        # EKS Pod 层 02 (大网段)
        "private-eks-pod02" = {
          is_public = false
          cidr      = "172.20.128.0/19"
          tags = {
            Name = "prod-soso-private-eks-pod02-1a"
          }
        }
      }
    },
    "ap-northeast-1c" = {
      subnets = {
        # 公有子网 - ALB/NLB
        "public-alb" = {
          is_public = true
          cidr      = "172.20.2.0/24"
          tags = {
            Name = "prod-soso-public-alb-1c"
          }
        }

        # 后端业务层
        "private-backend" = {
          is_public = false
          cidr      = "172.20.6.0/24"
          tags = {
            Name = "prod-soso-private-backend-1c"
          }
        }

        # 共享服务层
        "private-shared" = {
          is_public = false
          cidr      = "172.20.10.0/24"
          tags = {
            Name = "prod-soso-private-shared-1c"
          }
        }

        # 大数据业务层
        "private-bigdata" = {
          is_public = false
          cidr      = "172.20.14.0/24"
          tags = {
            Name = "prod-soso-private-bigdata-1c"
          }
        }

        # EKS Node 层 01
        "private-eks-node01" = {
          is_public = false
          cidr      = "172.20.18.0/24"
          tags = {
            Name = "prod-soso-private-eks-node01-1c"
          }
        }

        # EKS Node 层 02
        "private-eks-node02" = {
          is_public = false
          cidr      = "172.20.22.0/24"
          tags = {
            Name = "prod-soso-private-eks-node02-1c"
          }
        }

        # EKS Pod 层 01 (大网段)
        "private-eks-pod01" = {
          is_public = false
          cidr      = "172.20.64.0/19"
          tags = {
            Name = "prod-soso-private-eks-pod01-1c"
          }
        }

        # EKS Pod 层 02 (大网段) - 注意：原表格中写的是 72.20.160.0/19，应该是 172.20.160.0/19
        "private-eks-pod02" = {
          is_public = false
          cidr      = "172.20.160.0/19"
          tags = {
            Name = "prod-soso-private-eks-pod02-1c"
          }
        }
      }
    },
    "ap-northeast-1d" = {
      subnets = {
        # 公有子网 - ALB/NLB
        "public-alb" = {
          is_public = true
          cidr      = "172.20.3.0/24"
          tags = {
            Name = "prod-soso-public-alb-1d"
          }
        }

        # 后端业务层
        "private-backend" = {
          is_public = false
          cidr      = "172.20.7.0/24"
          tags = {
            Name = "prod-soso-private-backend-1d"
          }
        }

        # 共享服务层
        "private-shared" = {
          is_public = false
          cidr      = "172.20.11.0/24"
          tags = {
            Name = "prod-soso-private-shared-1d"
          }
        }

        # 大数据业务层
        "private-bigdata" = {
          is_public = false
          cidr      = "172.20.15.0/24"
          tags = {
            Name = "prod-soso-private-bigdata-1d"
          }
        }

        # EKS Node 层 01
        "private-eks-node01" = {
          is_public = false
          cidr      = "172.20.19.0/24"
          tags = {
            Name = "prod-soso-private-eks-node01-1d"
          }
        }

        # EKS Node 层 02
        "private-eks-node02" = {
          is_public = false
          cidr      = "172.20.23.0/24"
          tags = {
            Name = "prod-soso-private-eks-node02-1d"
          }
        }

        # EKS Pod 层 01 (大网段)
        "private-eks-pod01" = {
          is_public = false
          cidr      = "172.20.96.0/19"
          tags = {
            Name = "prod-soso-private-eks-pod01-1d"
          }
        }

        # EKS Pod 层 02 (大网段)
        "private-eks-pod02" = {
          is_public = false
          cidr      = "172.20.192.0/19"
          tags = {
            Name = "prod-soso-private-eks-pod02-1d"
          }
        }
      }
    }
  }
}

