locals {
  description = coalesce(var.description, format("%s parameter group", var.name))

  merged_mysql_params           = values(zipmap(concat(var.mysql_osl_standard_parameters[*].name, var.parameters[*].name), concat(var.mysql_osl_standard_parameters, var.parameters)))
  merged_mysql_aurora_params    = values(zipmap(concat(var.mysql_aurora_osl_standard_parameters[*].name, var.parameters[*].name), concat(var.mysql_aurora_osl_standard_parameters, var.parameters)))
  merged_postgres_params        = values(zipmap(concat(var.postgres_osl_standard_parameters[*].name, var.parameters[*].name), concat(var.postgres_osl_standard_parameters, var.parameters)))
  merged_postgres_aurora_params = values(zipmap(concat(var.postgres_aurora_osl_standard_parameters[*].name, var.parameters[*].name), concat(var.postgres_aurora_osl_standard_parameters, var.parameters)))
  merged_sqlserver_params       = values(zipmap(concat(var.sqlserver_osl_standard_parameters[*].name, var.parameters[*].name), concat(var.sqlserver_osl_standard_parameters, var.parameters)))
  merged_oracle_params          = values(zipmap(concat(var.oracle_osl_standard_parameters[*].name, var.parameters[*].name), concat(var.oracle_osl_standard_parameters, var.parameters)))
  mysql_param                   = length(regexall(".*mysql*", coalesce(var.family, "unset"))) > 0
  mysql_aurora_param            = length(regexall(".*aurora-mysql*", coalesce(var.family, "unset"))) > 0
  postgres_param                = length(regexall(".*postgres*", coalesce(var.family, "unset"))) > 0
  postgres_aurora_param         = length(regexall(".*aurora-postgresql*", coalesce(var.family, "unset"))) > 0
  sqlserver_param               = length(regexall(".*sqlserver*", coalesce(var.family, "unset"))) > 0
  oracle_param                  = length(regexall(".*oracle*", coalesce(var.family, "unset"))) > 0

}

resource "aws_db_parameter_group" "mysql" {
  count = var.create && local.mysql_param && !local.mysql_aurora_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    # for_each = var.parameters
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

resource "aws_db_parameter_group" "mysql_aurora" {
  count = var.create && local.mysql_aurora_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    for_each = local.merged_mysql_aurora_params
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

resource "aws_db_parameter_group" "postgres" {
  count = var.create && local.postgres_param && !local.postgres_aurora_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    # for_each = var.parameters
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

resource "aws_db_parameter_group" "postgres_aurora" {
  count = var.create && local.postgres_aurora_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    for_each = local.merged_postgres_aurora_params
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

resource "aws_db_parameter_group" "sqlserver" {
  count = var.create && local.sqlserver_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    # for_each = var.parameters
    for_each = local.merged_sqlserver_params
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

resource "aws_db_parameter_group" "oracle" {
  count = var.create && local.oracle_param ? 1 : 0

  name        = var.name
  description = local.description
  family      = var.family

  dynamic "parameter" {
    # for_each = var.parameters
    for_each = local.merged_oracle_params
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
