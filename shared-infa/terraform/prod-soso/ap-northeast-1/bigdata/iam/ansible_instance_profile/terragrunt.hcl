include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region
}

terraform {
  # New module: use local path to avoid missing module in older tf_modules_version tags
  source = "${get_terragrunt_dir()}/../../../../../../../shared-terraform-modules/iam_instance_profile"
}

inputs = {
  name_prefix            = "${local.env}-soso-bigdata-ansible"
  role_name              = "${local.env}-soso-bigdata-ansible-role"
  instance_profile_name  = "${local.env}-soso-bigdata-ansible-profile"
  policy_name            = "${local.env}-soso-bigdata-ansible-policy"

  # Minimal permissions for tools/gen_hosts_prod_soso_from_aws.py:
  # - sts:GetCallerIdentity (credential sanity check)
  # - ec2:DescribeInstances (query instances by tags)
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sts:GetCallerIdentity",
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
        ]
        Resource = "*"
      }
    ]
  })

  tags = merge(
    local.environment_vars.locals.environment_tags,
    local.account_vars.locals.common_tags,
    {
      Service = "ansible"
      Layer   = "bigdata"
      Name    = "${local.env}-soso-bigdata-ansible-profile"
    }
  )
}

