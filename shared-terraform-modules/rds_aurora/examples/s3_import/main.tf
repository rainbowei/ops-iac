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

resource "random_pet" "this" {
  length = 2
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

module "import_s3_bucket" {
  #checkov:skip=CKV_TF_1: These are just examples
  #checkov:skip=CKV_TF_2: We are pinning the version to ensure we are using a known version.
  source        = "git@gitlab.com:_bcgroup/infra/shared-terraform-modules.git//s3_bucket"
  bucket        = "${local.name}-${random_pet.this.id}"
  acl           = "private"
  force_destroy = true
  versioning = {
    enabled = true
  }
  attach_policy = false
  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        kms_master_key_id = "arn:aws:kms:ap-southeast-1:000000000000:key/00000000-0000-0000-0000-000000000000"
        sse_algorithm     = "aws:kms"
      }
    }
  }

}

data "aws_iam_policy_document" "s3_import_assume" {
  statement {
    actions = [
      "sts:AssumeRole",
    ]

    principals {
      type        = "Service"
      identifiers = ["rds.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "s3_import" {
  name                  = "${local.name}-${random_pet.this.id}"
  description           = "IAM role to allow RDS to import MySQL backup from S3"
  assume_role_policy    = data.aws_iam_policy_document.s3_import_assume.json
  force_detach_policies = true

  tags = local.tags
}

data "aws_iam_policy_document" "s3_import" {
  statement {
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
    ]

    resources = [
      module.import_s3_bucket.s3_bucket_arn
    ]
  }

  statement {
    actions = [
      "s3:GetObject",
    ]

    resources = [
      "${module.import_s3_bucket.s3_bucket_arn}/*",
    ]
  }
}

resource "aws_iam_role_policy" "s3_import" {
  name   = "${local.name}-${random_pet.this.id}"
  role   = aws_iam_role.s3_import.id
  policy = data.aws_iam_policy_document.s3_import.json

  # We need the files uploaded before the RDS instance is created, and the instance
  # also needs this role so this is an easy way of ensuring the backup is uploaded before
  # the instance creation starts
  provisioner "local-exec" {
    command = "unzip backup.zip && aws s3 sync ${path.module}/backup s3://${module.import_s3_bucket.s3_bucket_id}"
  }
}

################################################################################
# RDS Aurora Module
################################################################################

module "aurora" {
  source         = "../../"
  name_prefix    = "projectname-environmentname-servicename"
  engine         = "aurora-mysql"
  engine_version = "5.7.12"
  instance_class = "db.r5.large"
  instances = { a = {
    instance_class = "db.r5.large"
    #checkov:skip=CKV_AWS_118: Checkov failing to see that anhanced monitoring is being enabled here.
    monitoring_interval = 60
    monitoring_role_arn = module.aurora.enhanced_monitoring_iam_role_arn
  } }

  subnets                = module.existing_network.private_subnets_ids
  create_db_subnet_group = true

  iam_roles = {
    s3_import = {
      role_arn     = aws_iam_role.s3_import.arn
      feature_name = "s3Import"
    }
  }

  # S3 import https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/AuroraMySQL.Integrating.LoadFromS3.html
  s3_import = {
    source_engine_version = "5.7.12"
    bucket_name           = module.import_s3_bucket.s3_bucket_id
    ingestion_role        = aws_iam_role.s3_import.arn
  }

  skip_final_snapshot = true

  db_parameter_group_name         = aws_db_parameter_group.example.id
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.example.id
  enabled_cloudwatch_logs_exports = ["audit", "error", "general", "slowquery"]

  monitoring_interval = 60
  tags                = local.tags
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
