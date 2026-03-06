locals {
  parameter_groups = {
    "aurora-mysql5.7"     = one(aws_rds_cluster_parameter_group.mysql)
    "aurora-mysql8.0"     = one(aws_rds_cluster_parameter_group.mysql)
    "aurora-postgresql12" = one(aws_rds_cluster_parameter_group.postgres)
    "aurora-postgresql13" = one(aws_rds_cluster_parameter_group.postgres)
    "aurora-postgresql14" = one(aws_rds_cluster_parameter_group.postgres)
    "aurora-postgresql15" = one(aws_rds_cluster_parameter_group.postgres)
    "aurora-postgresql16" = one(aws_rds_cluster_parameter_group.postgres)
  }
  aurora_used = length(regexall(".*aurora*", coalesce(var.family, "unset"))) > 0
}

output "cluster_parameter_group_id" {
  description = "The db parameter group id"
  value       = var.create && local.aurora_used ? local.parameter_groups[var.family].id : "no_cluster_parameter_group_requested"
}

output "cluster_parameter_group_arn" {
  description = "The ARN of the db parameter group"
  value       = var.create && local.aurora_used ? local.parameter_groups[var.family].arn : "no_cluster_parameter_group_requested"
}
