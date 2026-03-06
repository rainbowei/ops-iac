locals {
  description = coalesce(var.description, format("%s parameter group", var.name))

  merged_mysql_params    = values(zipmap(concat(var.mysql_osl_standard_parameters[*].name, var.cluster_parameters[*].name), concat(var.mysql_osl_standard_parameters, var.cluster_parameters)))
  merged_postgres_params = values(zipmap(concat(var.postgres_osl_standard_parameters[*].name, var.cluster_parameters[*].name), concat(var.postgres_osl_standard_parameters, var.cluster_parameters)))
  mysql_param            = length(regexall(".*mysql*", coalesce(var.family, "unset"))) > 0
  postgres_param         = length(regexall(".*postgres*", coalesce(var.family, "unset"))) > 0
}

resource "aws_rds_cluster_parameter_group" "mysql" {
  count = var.create && local.mysql_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    for_each = local.merged_mysql_params
    content {
      name         = parameter.value.name
      value        = parameter.value.value
      apply_method = lookup(parameter.value, "apply_method", null)
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = var.name
    },
  )

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_rds_cluster_parameter_group" "postgres" {
  count = var.create && local.postgres_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    for_each = local.merged_postgres_params
    content {
      name         = parameter.value.name
      value        = parameter.value.value
      apply_method = lookup(parameter.value, "apply_method", null)
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = var.name
    },
  )

  lifecycle {
    create_before_destroy = true
  }
}
