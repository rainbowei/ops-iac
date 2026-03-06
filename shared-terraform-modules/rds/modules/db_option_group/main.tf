locals {
  merged_mysql_options     = values(zipmap(concat(var.mysql_osl_standard_options[*].option_name, var.options[*].option_name), concat(var.mysql_osl_standard_options, var.options)))
  merged_sqlserver_options = values(zipmap(concat(var.sqlserver_osl_standard_options[*].option_name, var.options[*].option_name), concat(var.sqlserver_osl_standard_options, var.options)))
  merged_oracle_options    = values(zipmap(concat(var.oracle_osl_standard_options[*].option_name, var.options[*].option_name), concat(var.oracle_osl_standard_options, var.options)))
  description              = coalesce(var.option_group_description, format("%s option group", var.name))
  mysql_option             = length(regexall(".*mysql*", coalesce(var.engine_name, "unset"))) > 0
  sqlserver_option         = length(regexall(".*sqlserver*", coalesce(var.engine_name, "unset"))) > 0
  oracle_option            = length(regexall(".*oracle*", coalesce(var.engine_name, "unset"))) > 0
}

resource "aws_db_option_group" "mysql" {
  count = var.create && local.mysql_option ? 1 : 0

  name                     = var.name
  option_group_description = local.description
  engine_name              = var.engine_name == "aurora-mysql" ? "mysql" : var.engine_name
  major_engine_version     = var.major_engine_version

  dynamic "option" {
    # for_each = var.options
    for_each = local.merged_mysql_options
    content {
      option_name                    = option.value.option_name
      port                           = lookup(option.value, "port", null)
      version                        = lookup(option.value, "version", null)
      db_security_group_memberships  = lookup(option.value, "db_security_group_memberships", null)
      vpc_security_group_memberships = lookup(option.value, "vpc_security_group_memberships", null)

      dynamic "option_settings" {
        for_each = lookup(option.value, "option_settings", [])
        content {
          name  = lookup(option_settings.value, "name", null)
          value = lookup(option_settings.value, "value", null)
        }
      }
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = var.name
    },
  )

  timeouts {
    delete = lookup(var.timeouts, "delete", null)
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_option_group" "sqlserver" {
  count = var.create && local.sqlserver_option ? 1 : 0

  name                     = var.name
  option_group_description = local.description
  engine_name              = var.engine_name
  major_engine_version     = var.major_engine_version

  dynamic "option" {
    # for_each = var.options
    for_each = local.merged_sqlserver_options
    content {
      option_name                    = option.value.option_name
      port                           = lookup(option.value, "port", null)
      version                        = lookup(option.value, "version", null)
      db_security_group_memberships  = lookup(option.value, "db_security_group_memberships", null)
      vpc_security_group_memberships = lookup(option.value, "vpc_security_group_memberships", null)

      dynamic "option_settings" {
        for_each = lookup(option.value, "option_settings", [])
        content {
          name  = lookup(option_settings.value, "name", null)
          value = lookup(option_settings.value, "value", null)
        }
      }
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = var.name
    },
  )

  timeouts {
    delete = lookup(var.timeouts, "delete", null)
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_option_group" "oracle" {
  count = var.create && local.oracle_option ? 1 : 0

  name                     = var.name
  option_group_description = local.description
  engine_name              = var.engine_name
  major_engine_version     = var.major_engine_version

  dynamic "option" {
    # for_each = var.options
    for_each = local.merged_oracle_options
    content {
      option_name                    = option.value.option_name
      port                           = lookup(option.value, "port", null)
      version                        = lookup(option.value, "version", null)
      db_security_group_memberships  = lookup(option.value, "db_security_group_memberships", null)
      vpc_security_group_memberships = lookup(option.value, "vpc_security_group_memberships", null)

      dynamic "option_settings" {
        for_each = lookup(option.value, "option_settings", [])
        content {
          name  = lookup(option_settings.value, "name", null)
          value = lookup(option_settings.value, "value", null)
        }
      }
    }
  }

  tags = merge(
    var.tags,
    {
      "Name" = var.name
    },
  )

  timeouts {
    delete = lookup(var.timeouts, "delete", null)
  }

  lifecycle {
    create_before_destroy = true
  }
}
