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
  source = "${get_repo_root()}/shared-terraform-modules/ecr_repositories"
}

inputs = {
  tags = merge(
    local.environment_vars.locals.environment_tags,
    local.account_vars.locals.common_tags,
    {
      Layer   = "devops"
      Service = "ecr"
    }
  )

  repositories = {
    # Default base image repo
    base_eclipse_temurin = {
      name                 = "base/eclipse-temurin"
      image_tag_mutability = "MUTABLE"
      scan_on_push         = true
      force_delete         = false
      tags = {
        Name = "base/eclipse-temurin"
      }
    }
  }
}

