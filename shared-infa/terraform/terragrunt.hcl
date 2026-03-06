# ---------------------------------------------------------------------------------------------------------------------
# TERRAGRUNT CONFIGURATION
# Terragrunt is a thin wrapper for Terraform that provides extra tools for working with multiple Terraform modules,
# remote state, and locking: https://github.com/gruntwork-io/terragrunt
# ---------------------------------------------------------------------------------------------------------------------

locals {
  # Automatically load account-level variables
  account_vars = read_terragrunt_config(find_in_parent_folders("account.hcl"))

  # Automatically load region-level variables
  region_vars = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  # Automatically load environment-level variables
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))

  # Extract the variables we need for easy access
  account_name       = local.account_vars.locals.account_name
  account_id         = local.account_vars.locals.aws_account_id
  vertical           = local.account_vars.locals.common_tags.vertical
  project_name       = local.account_vars.locals.common_tags.project
  org_name           = local.account_vars.locals.common_tags.org
  aws_region         = local.region_vars.locals.aws_region
  environment        = local.environment_vars.locals.environment_tags.environment
  tf_modules_version = local.environment_vars.locals.tf_modules_version
}

# Generate an AWS provider block
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
provider "aws" {
  region = "${local.aws_region}"

  # Only these AWS Account IDs may be operated on by this template
  allowed_account_ids = ["${local.account_id}"]

  default_tags {
    tags = {
      "vertical"    = "${local.vertical}",
      "project"     = "${local.project_name}",
      "environment" = "${local.environment}",
      "org"         = "${local.org_name}",
      "tf_modules"  = "${local.tf_modules_version}"
    }
  }
}
EOF
}

# Configure Terragrunt to automatically store tfstate files in an S3 bucket
remote_state {
  backend = "s3"
  config = {
    encrypt = true
    # S3 bucket 命名格式: terraform-state-{account_name}-{aws_account_id}-{aws_region}
    # 说明：S3 bucket 是全局唯一命名空间，必须加入 account_id 避免与其他账户冲突
    # 例如: terraform-state-prod-soso-564814118950-ap-northeast-1
    bucket = format("terraform-state-%s-%s-%s",
      local.account_name,
      local.account_id,
      local.aws_region
    )
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = local.aws_region
    dynamodb_table = "terraform-locks"
  }
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# GLOBAL PARAMETERS
# These variables apply to all configurations in this subfolder. These are automatically merged into the child
# `terragrunt.hcl` config via the include block.
# ---------------------------------------------------------------------------------------------------------------------

# Configure root level variables that all resources can inherit. This is especially helpful with multi-account configs
# where terraform_remote_state data sources are placed directly into the modules.
inputs = merge(
  local.account_vars.locals,
  local.region_vars.locals,
  local.environment_vars.locals,
)
