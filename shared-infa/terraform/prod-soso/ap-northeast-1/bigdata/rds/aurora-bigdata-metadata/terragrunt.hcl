include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars       = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars   = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars        = read_terragrunt_config(find_in_parent_folders("region.hcl"))
  env                = local.environment_vars.locals.environment_tags.environment
  account            = local.account_vars.locals.account_name
  account_id         = local.account_vars.locals.aws_account_id
  rds_instance_class = "db.t3.medium"
  service_name       = "aurora-bigdata-metadata"
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/rds_aurora?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs_merge_strategy_with_state  = "shallow"
  mock_outputs = {
    vpc_id                     = "vpc-MOCK"
    vpc_cidr_block             = "172.20.0.0/16"
    private_subnet_cidr_blocks = ["172.20.12.0/23"]
    private_subnets = {
      "private-bigdata" = [
        "subnet-00000000000000000",
        "subnet-00000000000000001",
        "subnet-00000000000000002",
      ]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../backend/security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      db = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix                     = "${local.env}-${local.service_name}"
  identifier                      = "${local.account}-${local.service_name}"
  name                            = "${local.env}-${local.service_name}"
  engine                          = "aurora-mysql"
  engine_version                  = "8.0.mysql_aurora.3.08.2"
  engine_mode                     = "provisioned"
  instance_class                  = local.rds_instance_class
  enabled_cloudwatch_logs_exports = ["audit", "error", "slowquery"]

  # Single instance
  instances = {
    main = {
      instance_name_overide = "${local.env}-${local.service_name}"
      instance_class        = local.rds_instance_class
    }
  }

  # Connection specification
  create_random_password          = true
  random_password_length          = 16
  master_username                 = "mysql_admin"
  port                            = "3306"
  instances_use_identifier_prefix = false

  # Security group
  create_security_group  = false
  vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.db.id]

  # Subnet group - use bigdata subnets
  subnets = dependency.network.outputs.private_subnets["private-bigdata"]

  # DB background maintenance
  preferred_maintenance_window = "sun:18:30-sun:20:30"
  preferred_backup_window      = "20:30-21:30"

  # Other config
  auto_minor_version_upgrade = false
  deletion_protection        = true
  storage_encrypted          = true

  iam_database_authentication_enabled = true
  performance_insights_enabled        = true

  tags = {
    Name    = "${local.env}-soso-${local.service_name}"
    Service = local.service_name
    Layer   = "bigdata"
  }
}

