name_prefix    = "projectname-environmentname-servicename"
engine         = "aurora-mysql"
engine_version = "5.7.12"
instances = {
  a = {
    instance_class = "db.r5.large"
    promotion_tier = 1
  }
  b = {
    instance_class = "db.r5.large"
    promotion_tier = 1
  }
  c = {
    instance_class = "db.r5.large"
    promotion_tier = 1
  }
}

subnets                = ["subnet-1234", "subnet-5678"]
create_db_subnet_group = true
create_security_group  = false
vpc_security_group_ids = ["sg1234", "sg5678"]

iam_database_authentication_enabled = true
create_random_password              = true

apply_immediately   = true
skip_final_snapshot = true

enabled_cloudwatch_logs_exports = ["audit", "error", "general", "slowquery"]
