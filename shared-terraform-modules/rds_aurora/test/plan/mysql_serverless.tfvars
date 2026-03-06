name_prefix       = "projectname-environmentname-servicename"
engine            = "aurora-mysql"
engine_mode       = "serverless"
storage_encrypted = true

create_db_subnet_group = true
subnets                = ["subnet-1234", "subnet-5678"]

monitoring_interval = 60

apply_immediately   = true
skip_final_snapshot = true

scaling_configuration = {
  auto_pause               = true
  min_capacity             = 2
  max_capacity             = 16
  seconds_until_auto_pause = 300
  timeout_action           = "ForceApplyCapacityChange"
}
