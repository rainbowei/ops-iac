provider "aws" {
  region = local.region
}

locals {
  name   = "example-${replace(basename(path.cwd), "_", "-")}"
  region = "ap-southeast-1"
  tags = {
    Owner       = "user"
    Environment = "dev"
  }
}

################################################################################
# Supporting Resources
################################################################################

resource "random_password" "master" {
  length = 10
}

module "network" {
  #checkov:skip=CKV_TF_1: These are just examples
  #checkov:skip=CKV_TF_2: We are pinning the version to ensure we are using a known version.
  source = "git@gitlab.com:_bcgroup/infra/shared-terraform-modules.git//network_v2"

  name_prefix    = "rds-example"
  vpc_cidr_block = "10.57.0.0/16"

  availability_zones = {
    "ap-southeast-1a" = {
      private_cidrs = {
        data = "10.57.10.0/24"
      }
    }
    "ap-southeast-1b" = {
      private_cidrs = {
        data = "10.57.11.0/24"
      }
    }
    "ap-southeast-1c" = {
      private_cidrs = {
        data = "10.57.12.0/24"
      }
    }
  }
}

################################################################################
# RDS Aurora Module
################################################################################

module "aurora" {
  source = "../../"

  name_prefix    = "projectname-environmentname-servicename"
  engine         = "aurora-mysql"
  engine_version = "5.7.12"
  instances = {
    a = {
      instance_class               = "db.r5.large"
      promotion_tier               = 1
      performance_insights_enabled = true
      #checkov:skip=CKV_AWS_118: Checkov failing to see that anhanced monitoring is being enabled here.
      monitoring_interval = 60
      monitoring_role_arn = module.aurora.enhanced_monitoring_iam_role_arn
    }
    b = {
      instance_class               = "db.r5.large"
      promotion_tier               = 1
      performance_insights_enabled = true
      monitoring_interval          = 60
      monitoring_role_arn          = module.aurora.enhanced_monitoring_iam_role_arn
    }
    c = {
      instance_class               = "db.r5.large"
      promotion_tier               = 1
      performance_insights_enabled = true
      monitoring_interval          = 60
      monitoring_role_arn          = module.aurora.enhanced_monitoring_iam_role_arn
    }
  }

  subnets                = module.network.private_subnets.data
  create_db_subnet_group = true
  vpc_security_group_ids = [module.network.default_security_group_id]

  monitoring_interval                 = 60
  iam_database_authentication_enabled = true
  master_password                     = random_password.master.result
  create_random_password              = false

  apply_immediately   = true
  skip_final_snapshot = true

  db_parameter_group_name         = aws_db_parameter_group.example.id
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.example.id
  enabled_cloudwatch_logs_exports = ["audit", "error", "general", "slowquery"]

  tags = local.tags
}

resource "aws_db_parameter_group" "example" {
  name        = "${local.name}-aurora-db-57-parameter-group"
  family      = "aurora-mysql5.7"
  description = "${local.name}-aurora-db-57-parameter-group"
  tags        = local.tags
}

resource "aws_rds_cluster_parameter_group" "example" {
  name        = "${local.name}-aurora-57-cluster-parameter-group"
  family      = "aurora-mysql5.7"
  description = "${local.name}-aurora-57-cluster-parameter-group"
  tags        = local.tags
}
