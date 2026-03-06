include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env          = local.environment_vars.locals.environment_tags.environment
  project_name = local.account_vars.locals.common_tags.project
  region       = local.region_vars.locals.aws_region

  service_name = "bigdata-kafka"
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/msk?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-bigdata" = [
        "subnet-00000000000000000",
        "subnet-00000000000000001",
        "subnet-00000000000000002",
      ]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../backend/security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      kafka = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix            = "${local.env}-sosovalue-${local.service_name}"
  kafka_version          = "3.5.1"
  number_of_broker_nodes = 3
  broker_instance_type   = "kafka.m5.large"
  ebs_volume_size        = 500

  subnet_ids = dependency.network.outputs.private_subnets["private-bigdata"]
  vpc_id     = dependency.network.outputs.vpc_id

  security_group_ids = [dependency.security_groups.outputs.security_groups.kafka.id]

  # Encryption settings
  client_broker_encryption = "TLS"

  # Monitoring
  enhanced_monitoring     = "PER_BROKER"
  cloudwatch_logs_enabled = true

  # Kafka configuration
  auto_create_topics_enable  = true
  default_replication_factor = 3
  min_insync_replicas        = 2
  num_partitions             = 3
  log_retention_hours        = 168

  tags = {
    Name    = "${local.env}-sosovalue-${local.service_name}"
    Service = local.service_name
    Layer   = "bigdata"
  }
}

