# Set account-wide variables. These are automatically pulled in to configure the remote state bucket in the root
# terragrunt.hcl configuration.
locals {
  account_name     = "prod-soso"
  environment_type = "prod"
  aws_account_id   = "619071311647"

  sso_admin_role = "AWSReservedSSO_AdministratorAccess_8ae2c2580b639f43"

  common_tags = {
    vertical = "soso"
    project  = "default"
    org      = "aws"
  }
}

