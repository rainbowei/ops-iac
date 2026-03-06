name_prefix    = "projectname-environmentname-servicename"
engine         = "aurora-postgresql"
engine_version = "11.12"
instances = {
  a = {
    instance_class = "db.r5.large"
  }
  b = {
    instance_name_overide = "static-member-1"
    instance_class        = "db.r5.large"
  }
  c = {
    instance_name_overide = "excluded-member-1"
    instance_class        = "db.r5.large"
    promotion_tier        = 15
  }
}

endpoints = {
  static = {
    identifier     = "static-custom-endpt"
    type           = "ANY"
    static_members = ["static-member-1"]
    tags           = { Endpoint = "static-members" }
  }
  excluded = {
    identifier       = "excluded-custom-endpt"
    type             = "READER"
    excluded_members = ["excluded-member-1"]
    tags             = { Endpoint = "excluded-members" }
  }
}

create_db_subnet_group          = true
subnets                         = ["subnet-1234", "subnet-5678"]
db_parameter_group_name         = "db_parameter_group_example.id"
db_cluster_parameter_group_name = "cluster_parameter_group_example.id"

iam_database_authentication_enabled = true
create_random_password              = true

apply_immediately   = true
skip_final_snapshot = true

enabled_cloudwatch_logs_exports = ["postgresql"]
