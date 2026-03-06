# Set account-wide variables. These are automatically pulled in to configure the remote state bucket in the root
# terragrunt.hcl configuration.
locals {
  account_name     = "prod-ops"
  environment_type = "prod"
  aws_account_id   = "619071311647"  # 如果是同一个 AWS 账户，保持相同；否则请更新

  sso_admin_role = "AWSReservedSSO_AdministratorAccess_8ae2c2580b639f43"

  common_tags = {
    vertical = "ops"
    project  = "default"
    org      = "aws"
  }
}

