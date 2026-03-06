include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))
  env              = local.environment_vars.locals.environment_tags.environment
  account          = local.account_vars.locals.account_name
  account_id       = local.account_vars.locals.aws_account_id
  org              = local.account_vars.locals.common_tags.org
  aws_region       = local.region_vars.locals.aws_region
  service_name     = "postgres-main"
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/rds?ref=${local.environment_vars.locals.tf_modules_version}"
}

inputs = {
  name_prefix                    = local.service_name
  identifier                     = local.env
  family                         = "aurora-postgresql16"
  cluster_family                 = "aurora-postgresql16"
  engine                         = "aurora-postgresql"
  engine_version                 = "16.4"
  major_engine_version           = "16"
  create_db_instance             = false
  create_db_subnet_group         = false
  create_db_parameter_group      = true
  create_cluster_parameter_group = true
  create_db_option_group         = false

  # PostgreSQL cluster parameters
  cluster_parameters = [
    {
      name  = "log_statement"
      value = "ddl"
    },
    {
      name  = "log_min_duration_statement"
      value = "1000"
    },
    {
      name  = "log_connections"
      value = "1"
    },
    {
      name  = "log_disconnections"
      value = "1"
    },
    {
      name  = "shared_preload_libraries"
      value = "pg_stat_statements"
      apply_method = "pending-reboot"
    }
  ]

  # PostgreSQL db parameters
  parameters = [
    {
      name  = "log_statement"
      value = "ddl"
    },
    {
      name  = "log_min_duration_statement"
      value = "1000"
    }
  ]
}

