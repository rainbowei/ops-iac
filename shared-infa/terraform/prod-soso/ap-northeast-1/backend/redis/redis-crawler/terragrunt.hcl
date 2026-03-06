include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))
  env              = local.environment_vars.locals.environment_tags.environment
  service_name     = "redis-crawler"
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/redis?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs_merge_strategy_with_state  = "shallow"
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-backend" = [
        "subnet-00000000000000000",
        "subnet-00000000000000001",
        "subnet-00000000000000002",
      ]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      redis = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix        = "${local.env}-soso-${local.service_name}"
  type               = "cache.t3.micro"
  engine_version     = "7.0"
  family             = "redis7"
  port               = 6379
  subnet_ids         = dependency.network.outputs.private_subnets["private-backend"]
  security_group_ids = [dependency.security_groups.outputs.security_groups.redis.id]

  # 非集群模式（主从复制）
  cluster_mode_enabled  = false
  number_cache_clusters = 2   # 1主1从

  # 多可用区高可用配置
  automatic_failover_enabled = true   # 启用自动故障转移
  multi_az_enabled           = true   # 启用多可用区部署
  
  snapshot_retention_limit   = 7
  auto_minor_version_upgrade = false  # 禁用自动升级次要版本

  tags = {
    Name    = "${local.env}-soso-${local.service_name}"
    Service = local.service_name
    Layer   = "backend"
  }
}

