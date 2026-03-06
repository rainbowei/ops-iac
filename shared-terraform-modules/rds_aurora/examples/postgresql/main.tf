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

module "existing_network" {
  #checkov:skip=CKV_TF_1: These are just examples
  #checkov:skip=CKV_TF_2: We are pinning the version to ensure we are using a known version.
  source = "git@gitlab.com:_bcgroup/infra/shared-terraform-modules.git//existing_network_v2"

  vpc_name = "rds-example-vpc"

  subnets = {
    private = {
      data = "rds-example-private-net-*"
    }
  }

}

################################################################################
# RDS Aurora Module
################################################################################

module "aurora" {
  source = "../../"

  name_prefix    = "projectname-environmentname-servicename"
  engine         = "aurora-postgresql"
  engine_version = "11.12"
  instances = {
    a = {
      instance_class = "db.r5.large"
      #checkov:skip=CKV_AWS_118: Checkov failing to see that anhanced monitoring is being enabled here.
      monitoring_interval = 60
      monitoring_role_arn = module.aurora.enhanced_monitoring_iam_role_arn
    }
    b = {
      instance_name_overide = "static-member-1"
      instance_class        = "db.r5.large"
      monitoring_interval   = 60
      monitoring_role_arn   = module.aurora.enhanced_monitoring_iam_role_arn
    }
    c = {
      instance_name_overide = "excluded-member-1"
      instance_class        = "db.r5.large"
      promotion_tier        = 15
      monitoring_interval   = 60
      monitoring_role_arn   = module.aurora.enhanced_monitoring_iam_role_arn
    }
  }

  endpoints = {
    static = {
      identifier     = "static-custom-endpt"
      type           = "ANY"
      static_members = ["static-member-1"]
      tags           = { Endpoint = "static-members" }
    }
    excluded = {
      identifier       = "excluded-custom-endpt"
      type             = "READER"
      excluded_members = ["excluded-member-1"]
      tags             = { Endpoint = "excluded-members" }
    }
  }

  create_db_subnet_group = true
  subnets                = module.existing_network.private_subnets_ids

  iam_database_authentication_enabled = true
  master_password                     = random_password.master.result
  create_random_password              = false

  apply_immediately   = true
  skip_final_snapshot = true

  db_parameter_group_name         = aws_db_parameter_group.example.id
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.example.id
  enabled_cloudwatch_logs_exports = ["postgresql"]

  monitoring_interval = 60
  tags                = local.tags
}

resource "aws_db_parameter_group" "example" {
  name        = "${local.name}-aurora-db-postgres11-parameter-group"
  family      = "aurora-postgresql11"
  description = "${local.name}-aurora-db-postgres11-parameter-group"
  tags        = local.tags

}

resource "aws_rds_cluster_parameter_group" "example" {
  name        = "${local.name}-aurora-postgres11-cluster-parameter-group"
  family      = "aurora-postgresql11"
  description = "${local.name}-aurora-postgres11-cluster-parameter-group"
  tags        = local.tags

  parameter {
    name  = "log_statement"
    value = "ddl"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1"
  }

}
