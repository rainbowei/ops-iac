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
  org                = local.account_vars.locals.common_tags.org
  rds_instance_class = "db.r6g.large"
  service_name       = "postgres-main"
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/rds_aurora?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs_merge_strategy_with_state  = "shallow"
  mock_outputs = {
    vpc_id                     = "vpc-MOCK"
    vpc_cidr_block             = "172.20.0.0/16"
    private_subnet_cidr_blocks = ["172.20.8.0/23"]
    private_subnets = {
      "private-shared" = [
        "subnet-00000000000000000",
        "subnet-00000000000000000",
      ]
    }
  }
}

dependency "rds_parameters" {
  config_path                             = "../rds_parameters"
  skip_outputs                            = lookup(local.environment_vars.locals, "skip_outputs", false)
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs_merge_strategy_with_state  = "shallow"
  mock_outputs = {
    db_parameter_group_id      = "db-parameter-group-id-123"
    cluster_parameter_group_id = "clus-parameter-group-id-123"
  }
}

inputs = {
  name_prefix                     = "${local.env}-${local.service_name}"
  identifier                      = local.account
  name                            = "${local.env}-${local.service_name}"
  engine                          = "aurora-postgresql"
  engine_version                  = "16.4"
  engine_mode                     = "provisioned"
  instance_class                  = local.rds_instance_class
  enabled_cloudwatch_logs_exports = ["postgresql"]

  # Instances
  instances = {
    a = {
      instance_name_overide = "${local.env}-${local.service_name}-a"
      instance_class        = local.rds_instance_class
    }
    b = {
      instance_name_overide = "${local.env}-${local.service_name}-b"
      instance_class        = local.rds_instance_class
    }
  }

  # Connection specification
  create_random_password          = true
  random_password_length          = 16
  master_username                 = "postgres_admin"
  port                            = "5432"
  instances_use_identifier_prefix = false

  # Security group - 使用模块自动创建的安全组
  create_security_group = true

  # Subnet group
  subnets = dependency.network.outputs.private_subnets["private-shared"]

  # DB parameter groups
  db_parameter_group_name         = dependency.rds_parameters.outputs.db_parameter_group_id
  db_cluster_parameter_group_name = dependency.rds_parameters.outputs.cluster_parameter_group_id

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
    Service = local.service_name
    Layer   = "shared"
  }
}

