include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  account_name = local.account_vars.locals.account_name
  aws_region   = local.region_vars.locals.aws_region
}

# 第一次 bootstrap 时，S3 bucket / DynamoDB table 还不存在，
# 所以这个模块必须先用本地 state 跑一次来创建它们。
remote_state {
  backend = "local"
  config = {
    path = "${get_terragrunt_dir()}/terraform.tfstate"
  }
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/tfstate_backend?ref=${local.environment_vars.locals.tf_modules_version}"
}

inputs = {
  bucket_name         = "terraform-state-${local.account_name}-${local.account_vars.locals.aws_account_id}-${local.aws_region}"
  dynamodb_table_name = "terraform-locks"
  # New environment default: create the lock table.
  # If the table already exists (e.g. previously bootstrapped), set env var CREATE_DYNAMODB_LOCK_TABLE=false to reuse.
  create_dynamodb_table = tobool(get_env("CREATE_DYNAMODB_LOCK_TABLE", "true"))

  tags = merge(
    local.account_vars.locals.common_tags,
    {
      Name    = "terraform-backend"
      Service = "terraform-state"
      Layer   = "bootstrap"
    }
  )
}

