name_prefix    = "projectname-environmentname-servicename"
engine         = "aurora-postgresql"
engine_version = "11.12"
instance_class = "db.r6g.large"
instances = { 1 = {
  instance_class      = "db.r5.large"
  monitoring_role_arn = "monitoring_role_arn_goes_here"
  monitoring_interval = 60
  }
}

create_db_subnet_group = true
subnets                = ["subnet-1234", "subnet-5678"]

autoscaling_enabled      = true
autoscaling_min_capacity = 1
autoscaling_max_capacity = 5

monitoring_interval           = 60
iam_role_name                 = "rds-monitor-role"
iam_role_use_name_prefix      = true
iam_role_description          = "RDS enhanced monitoring IAM role"
iam_role_path                 = "/autoscaling/"
iam_role_max_session_duration = 7200

apply_immediately               = true
skip_final_snapshot             = true
enabled_cloudwatch_logs_exports = ["postgresql"]
