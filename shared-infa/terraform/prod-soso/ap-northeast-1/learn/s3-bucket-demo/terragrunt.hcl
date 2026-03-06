include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  aws_account_id = local.account_vars.locals.aws_account_id
  aws_region     = local.region_vars.locals.aws_region
  env            = local.environment_vars.locals.environment_tags.environment
}

terraform {
  # 学习/开发用：直接引用仓库内本地 module（不走 git ref）
  source = "${get_repo_root()}//shared-terraform-modules/demo-s3-bucket"
}

inputs = {
  # S3 bucket 是全局唯一命名空间：建议包含 account+region+用途
  bucket_name = format("learn-%s-%s-s3-bucket-demo", local.aws_account_id, local.aws_region)

  tags = {
    Name    = "learn-s3-bucket-demo"
    Service = "learning"
    Env     = local.env
  }
}

