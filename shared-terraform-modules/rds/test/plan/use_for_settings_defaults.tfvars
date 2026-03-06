name_prefix                    = "osl-vertical"
create_db_parameter_group      = true
create_cluster_parameter_group = true
create_db_option_group         = true
family                         = "aurora-mysql8.0"
engine                         = "mysql"
major_engine_version           = "8.0"
identifier                     = "example-app"
# What we disable
create_db_instance     = false
create_db_subnet_group = false
create_monitoring_role = false
create_random_password = false
