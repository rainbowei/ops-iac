locals {
  option_groups = {
    ""                = "no_option_group"
    postgres          = "no_option_group"
    aurora-postgresql = "no_option_group"
    mysql             = one(aws_db_option_group.mysql)
    aurora-mysql      = one(aws_db_option_group.mysql)
    mariadb           = one(aws_db_option_group.mysql)
    sqlserver-ee      = one(aws_db_option_group.sqlserver)
    sqlserver-ex      = one(aws_db_option_group.sqlserver)
    sqlserver-se      = one(aws_db_option_group.sqlserver)
    sqlserver-web     = one(aws_db_option_group.sqlserver)
    oracle-ee         = one(aws_db_option_group.oracle)
    oracle-se2        = one(aws_db_option_group.oracle)
  }
  postgres_check = length(regexall(".*postgres*", coalesce(var.engine_name, "unset"))) > 0
}

output "db_option_group_id" {
  description = "The db option group id"
  value       = var.create && !local.postgres_check ? local.option_groups[var.engine_name].id : "no_option_group_requested"
}

output "db_option_group_arn" {
  description = "The ARN of the db option group"
  value       = var.create && !local.postgres_check ? local.option_groups[var.engine_name].arn : "no_option_group_requested"
}
