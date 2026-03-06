
locals {
  parameter_groups = {
    ""                    = one(aws_db_parameter_group.mysql)
    "mysql5.7"            = one(aws_db_parameter_group.mysql)
    "mysql8.0"            = one(aws_db_parameter_group.mysql)
    "mariadb10.5"         = one(aws_db_parameter_group.mysql)
    "mariadb10.6"         = one(aws_db_parameter_group.mysql)
    "aurora-mysql5.7"     = one(aws_db_parameter_group.mysql_aurora)
    "aurora-mysql8.0"     = one(aws_db_parameter_group.mysql_aurora)
    "aurora-postgresql12" = one(aws_db_parameter_group.postgres_aurora)
    "aurora-postgresql13" = one(aws_db_parameter_group.postgres_aurora)
    "aurora-postgresql14" = one(aws_db_parameter_group.postgres_aurora)
    "aurora-postgresql15" = one(aws_db_parameter_group.postgres_aurora)
    "aurora-postgresql16" = one(aws_db_parameter_group.postgres_aurora)
    "postgres13"          = one(aws_db_parameter_group.postgres)
    "postgres14"          = one(aws_db_parameter_group.postgres)
    "postgres15"          = one(aws_db_parameter_group.postgres)
    "postgres16"          = one(aws_db_parameter_group.postgres)
    "sqlserver-ee-14.0"   = one(aws_db_parameter_group.sqlserver)
    "sqlserver-ee-15.0"   = one(aws_db_parameter_group.sqlserver)
    "sqlserver-se-14.0"   = one(aws_db_parameter_group.sqlserver)
    "sqlserver-se-15.0"   = one(aws_db_parameter_group.sqlserver)
    "sqlserver-ex-14.0"   = one(aws_db_parameter_group.sqlserver)
    "sqlserver-ex-15.0"   = one(aws_db_parameter_group.sqlserver)
    "sqlserver-web-14.0"  = one(aws_db_parameter_group.sqlserver)
    "sqlserver-web-15.0"  = one(aws_db_parameter_group.sqlserver)
    "oracle-ee-19"        = one(aws_db_parameter_group.oracle)
    "oracle-se2-19"       = one(aws_db_parameter_group.oracle)
  }
}

output "db_parameter_group_id" {
  description = "The db parameter group id"
  value       = var.create && var.family != "" ? local.parameter_groups[var.family].id : "no_parameter_group_requested"
}

output "db_parameter_group_arn" {
  description = "The ARN of the db parameter group"
  value       = var.create && var.family != "" ? local.parameter_groups[var.family].arn : "no_parameter_group_requested"
}
