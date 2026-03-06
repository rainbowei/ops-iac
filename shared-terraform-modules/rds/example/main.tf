provider "aws" {
  region = local.region
}

locals {
  name   = "example-osl-rds"
  region = "ap-southeast-1"
  tags = {
    Owner       = "user"
    Environment = "dev"
  }
}

################################################################################
# RDS Module
################################################################################

module "db" {
  source = "../"

  identifier  = local.name
  name_prefix = "osl-vertical"

  engine               = "mysql"
  engine_version       = "8.0.20"
  family               = "mysql8.0" # DB parameter group
  major_engine_version = "8.0"      # DB option group
  instance_class       = "db.t3.large"

  allocated_storage     = 20
  max_allocated_storage = 100
  storage_encrypted     = true

  username = "rdsadmin"
  password = "YourPwdShouldBeLongAndSecure!"
  port     = 3306

  multi_az               = true
  subnet_ids             = data.aws_subnets.subnets.ids
  vpc_security_group_ids = ["sg-12345678"]

  maintenance_window              = "Mon:00:00-Mon:02:00"
  backup_window                   = "00:00-02:00"
  enabled_cloudwatch_logs_exports = ["general"]

  backup_retention_period = 14
  skip_final_snapshot     = true
  deletion_protection     = false

  performance_insights_enabled          = true
  performance_insights_retention_period = 7
  create_monitoring_role                = true
  monitoring_interval                   = 60

  parameters = [
    {
      name  = "character_set_client"
      value = "utf8mb4"
    },
    {
      name  = "character_set_server"
      value = "utf8mb4"
    }
  ]

  create_cluster_parameter_group = true
  cluster_family                 = "aurora-mysql8.0"
  cluster_parameters = [
    {
      name  = "thread_cache_size"
      value = "20"
    }
  ]

}
