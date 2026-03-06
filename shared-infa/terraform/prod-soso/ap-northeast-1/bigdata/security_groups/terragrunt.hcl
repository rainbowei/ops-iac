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
      private-bigdata = ["172.20.12.0/23", "172.20.14.0/24", "172.20.15.0/24"]
      private-backend = ["172.20.4.0/23", "172.20.6.0/24", "172.20.7.0/24"]
      private-shared  = ["172.20.8.0/23", "172.20.10.0/24", "172.20.11.0/24"]
    }
    public_subnet_cidr_blocks_group = {
      public-alb = ["172.20.0.0/23", "172.20.2.0/24", "172.20.3.0/24"]
    }
  }
}

inputs = {
  name_prefix = "${local.env}-soso-bigdata"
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
    allow-ssh-vpc = {
      port        = 22
      cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
      description = "Allow SSH from VPC"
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
    # 大数据服务安全组
    bigdata-app = {
      description = "Security group for bigdata application servers"
      ingress = {
        allow-ssh = {
          template_name = "allow-ssh-vpc"
        }
        allow-ssh-from-prod-ops = {
          template_name = "allow-ssh-prod-ops"
        }
        allow-bigdata = {
          port        = 8080
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow internal bigdata communication"
        }
        allow-backend = {
          port        = 8080
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access bigdata services"
        }
      }
      egress = {
        # Allow Ansible control host to SSH to bigdata nodes (if default egress is restricted/removed)
        allow-ssh-to-bigdata = {
          port        = 22
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow SSH egress to bigdata subnets"
        }
        allow-rds = {
          port        = 5432
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-shared"]
          description = "Allow access to RDS"
        }
        allow-redis = {
          port        = 6379
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow access to Redis"
        }
        allow-kafka = {
          port        = 9092
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow access to Kafka"
        }
        allow-https = {
          template_name = "allow-https"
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
      description = "Security group for bigdata RDS databases"
      ingress = {
        allow-bigdata-postgres = {
          port        = 5432
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow bigdata to access PostgreSQL"
        }
        allow-bigdata-mysql = {
          port        = 3306
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow bigdata to access MySQL"
        }
      }
    }

    # Redis 安全组
    redis = {
      description = "Security group for bigdata Redis"
      ingress = {
        allow-bigdata = {
          port        = 6379
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow bigdata to access Redis"
        }
        allow-backend = {
          port        = 6379
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access Redis"
        }
      }
    }

    # Kafka/MSK 安全组
    kafka = {
      description = "Security group for bigdata Kafka/MSK"
      ingress = {
        allow-bigdata = {
          port        = 9092
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow bigdata to access Kafka"
        }
        allow-bigdata-tls = {
          port        = 9094
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow bigdata to access Kafka TLS"
        }
        allow-backend = {
          port        = 9092
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-backend"]
          description = "Allow backend to access Kafka"
        }
      }
    }

    # Starrocks 安全组
    starrocks = {
      description = "Security group for Starrocks"
      ingress = {
        allow-ssh = {
          template_name = "allow-ssh-vpc"
        }
        allow-ssh-from-prod-ops = {
          template_name = "allow-ssh-prod-ops"
        }
        allow-fe-http = {
          port        = 8030
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow Starrocks FE HTTP"
        }
        allow-fe-rpc = {
          port        = 9020
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow Starrocks FE RPC"
        }
        allow-be-http = {
          port        = 8040
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow Starrocks BE HTTP"
        }
        allow-be-heartbeat = {
          port        = 9050
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow Starrocks BE heartbeat"
        }
        allow-be-brpc = {
          port        = 8060
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow Starrocks BE brpc"
        }
        allow-mysql = {
          port        = 9030
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow Starrocks MySQL protocol"
        }
      }
    }

    # Hadoop 安全组
    hadoop = {
      description = "Security group for Hadoop cluster"
      ingress = {
        allow-ssh = {
          template_name = "allow-ssh-vpc"
        }
        allow-ssh-from-prod-ops = {
          template_name = "allow-ssh-prod-ops"
        }
        # Zookeeper (co-located with Hadoop nodes)
        allow-zk-client = {
          port        = 2181
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow ZooKeeper client port"
        }
        allow-zk-quorum = {
          port        = 2888
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow ZooKeeper quorum port"
        }
        allow-zk-election = {
          port        = 3888
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow ZooKeeper leader election port"
        }
        allow-hdfs-namenode = {
          port        = 9000
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow HDFS NameNode"
        }
        allow-hdfs-namenode-rpc = {
          port        = 8020
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow HDFS NameNode RPC (8020)"
        }
        allow-hdfs-namenode-ui = {
          port        = 9870
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow HDFS NameNode UI"
        }
        allow-journalnode-qjm = {
          port        = 8485
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow HDFS QJM (JournalNode 8485)"
        }
        allow-hdfs-datanode = {
          port        = 9866
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow HDFS DataNode"
        }
        allow-hdfs-datanode-ui = {
          port        = 9864
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow HDFS DataNode UI"
        }
        allow-yarn-rm = {
          port        = 8088
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow YARN ResourceManager"
        }
        allow-yarn-nm = {
          port        = 8042
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow YARN NodeManager"
        }
        allow-mr-history = {
          port        = 19888
          cidr_blocks = dependency.network.outputs.private_subnet_cidr_blocks_group["private-bigdata"]
          description = "Allow MapReduce JobHistory"
        }
      }
      # IMPORTANT: SG egress is empty in console => all outbound blocked.
      # Hadoop HA/QJM requires nodes to connect to each other (e.g. 8485), so allow VPC-internal egress.
      egress = {
        allow-all-vpc = {
          from_port   = 0
          to_port     = 0
          protocol    = "-1"
          cidr_blocks = [dependency.network.outputs.vpc_cidr_block]
          description = "Allow all egress within VPC (required for Hadoop intra-cluster traffic)"
        }
      }
    }
  }
}
