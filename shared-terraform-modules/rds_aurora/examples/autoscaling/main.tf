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
  instance_class = "db.r6g.large"
  instances = { 1 = {
    instance_class = "db.r5.large"
    #checkov:skip=CKV_AWS_118: Checkov failing to see that anhanced monitoring is being enabled here.
    monitoring_role_arn = module.aurora.enhanced_monitoring_iam_role_arn
    monitoring_interval = 60
    }
  }

  subnets                = module.existing_network.private_subnets_ids
  create_db_subnet_group = true

  autoscaling_enabled      = true
  autoscaling_min_capacity = 1
  autoscaling_max_capacity = 5

  monitoring_interval           = 60
  iam_role_name                 = "${local.name}-monitor"
  iam_role_use_name_prefix      = true
  iam_role_description          = "${local.name} RDS enhanced monitoring IAM role"
  iam_role_path                 = "/autoscaling/"
  iam_role_max_session_duration = 7200

  apply_immediately   = true
  skip_final_snapshot = true

  db_parameter_group_name         = aws_db_parameter_group.example.id
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.example.id
  enabled_cloudwatch_logs_exports = ["postgresql"]

  tags = local.tags
}

resource "aws_db_parameter_group" "example" {
  name_prefix = "${local.name}-aurora-db-postgres11-parameter-group"
  family      = "aurora-postgresql11"
  description = "${local.name}-aurora-db-postgres11-parameter-group"
  tags        = local.tags
}

resource "aws_rds_cluster_parameter_group" "example" {
  name_prefix = "${local.name}-aurora-postgres11-cluster-parameter-group"
  family      = "aurora-postgresql11"
  description = "${local.name}-aurora-postgres11-cluster-parameter-group"
  tags        = local.tags
}

module "disabled_aurora" {
  name_prefix = "projectname-environmentname-servicename"
  source      = "../../"

  create_cluster = false
}
