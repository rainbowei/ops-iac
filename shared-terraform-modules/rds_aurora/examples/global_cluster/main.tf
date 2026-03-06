provider "aws" {
  region = local.primary.region
}

provider "aws" {
  alias  = "secondary"
  region = local.secondary.region
}

locals {
  name = "example-${replace(basename(path.cwd), "_", "-")}"
  primary = {
    region      = "ap-southeast-1"
    cidr_prefix = "10.99"
  }
  secondary = {
    region      = "ap-east-1"
    cidr_prefix = "10.98"
  }
  tags = {
    Owner       = "user"
    Environment = "dev"
  }
}

data "aws_caller_identity" "current" {}

################################################################################
# Supporting Resources
################################################################################

module "primary_existing_network" {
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

module "secondary_network" {
  #checkov:skip=CKV_TF_1: These are just examples
  #checkov:skip=CKV_TF_2: We are pinning the version to ensure we are using a known version.
  source = "git@gitlab.com:_bcgroup/infra/shared-terraform-modules.git//network_v2"

  #providers = { aws = aws.secondary }
  # better to use ap-southeast-3 jakara but our AWS account have no perms to that at present and ap-east-1 does not as yet support global clusters

  name_prefix    = "rds-example"
  vpc_cidr_block = "10.56.0.0/16"

  availability_zones = {
    "ap-east-1a" = {
      private_cidrs = {
        data = "10.56.10.0/24"
      }
    }
    "ap-east-1b" = {
      private_cidrs = {
        data = "10.56.11.0/24"
      }
    }
    "ap-east-1c" = {
      private_cidrs = {
        data = "10.56.12.0/24"
      }
    }
  }
}

################################################################################
# RDS Aurora Module
################################################################################

resource "aws_rds_global_cluster" "this" {
  global_cluster_identifier = local.name
  engine                    = "aurora-postgresql"
  engine_version            = "11.12"
  database_name             = "example_db"
  storage_encrypted         = true
}

module "aurora_primary" {
  source = "../../"

  name_prefix    = "projectname-environmentname-servicename"
  database_name  = aws_rds_global_cluster.this.database_name
  engine         = aws_rds_global_cluster.this.engine
  engine_version = aws_rds_global_cluster.this.engine_version
  instance_class = "db.r6g.large"
  instances = { for i in range(2) : i => {
    instance_class = "db.r5.large"
    #checkov:skip=CKV_AWS_118: Checkov failing to see that anhanced monitoring is being enabled here.
    monitoring_interval = 60
    monitoring_role_arn = module.aurora_primary.enhanced_monitoring_iam_role_arn
  } }

  subnets                = module.primary_existing_network.private_subnets.data
  create_db_subnet_group = true

  skip_final_snapshot = true
  monitoring_interval = 60
  tags                = local.tags
}

module "aurora_secondary" {
  source = "../../"

  providers = { aws = aws.secondary }

  is_primary_cluster = false

  name_prefix    = "projectname-environmentname-servicename"
  engine         = aws_rds_global_cluster.this.engine
  engine_version = aws_rds_global_cluster.this.engine_version
  source_region  = local.primary.region
  instance_class = "db.r6g.large"
  instances = { for i in range(2) : i => {
    instance_class      = "db.r5.large"
    monitoring_interval = 60
    monitoring_role_arn = module.aurora_secondary.enhanced_monitoring_iam_role_arn
  } }

  subnets                = module.secondary_network.private_subnets.data
  create_db_subnet_group = true

  monitoring_interval = 60
  skip_final_snapshot = true

  depends_on = [
    module.aurora_primary
  ]

  tags = local.tags
}
