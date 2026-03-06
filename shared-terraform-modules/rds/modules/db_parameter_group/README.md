# aws_db_parameter_group

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.7, < 1.9 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | 5.34.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | 5.34.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_db_parameter_group.mysql](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_parameter_group) | resource |
| [aws_db_parameter_group.mysql_aurora](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_parameter_group) | resource |
| [aws_db_parameter_group.oracle](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_parameter_group) | resource |
| [aws_db_parameter_group.postgres](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_parameter_group) | resource |
| [aws_db_parameter_group.postgres_aurora](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_parameter_group) | resource |
| [aws_db_parameter_group.sqlserver](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_parameter_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_create"></a> [create](#input\_create) | Whether to create this resource or not? | `bool` | `true` | no |
| <a name="input_description"></a> [description](#input\_description) | The description of the DB parameter group | `string` | `""` | no |
| <a name="input_family"></a> [family](#input\_family) | The child-level family of the DB parameter group | `string` | `null` | no |
| <a name="input_mysql_aurora_osl_standard_parameters"></a> [mysql\_aurora\_osl\_standard\_parameters](#input\_mysql\_aurora\_osl\_standard\_parameters) | A list of DB parameter maps to apply for MySQL instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "max_connections",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "log_error_verbosity",<br>    "value": "2"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "tmp_table_size",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_heap_table_size",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "innodb_status_output_locks",<br>    "value": "1"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "thread_cache_size",<br>    "value": "18"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_allowed_packet",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "performance_schema",<br>    "value": "1"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "performance-schema-consumer-events-waits-current",<br>    "value": "ON"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "performance-schema-instrument",<br>    "value": "wait/%=ON"<br>  }<br>]</pre> | no |
| <a name="input_mysql_osl_standard_parameters"></a> [mysql\_osl\_standard\_parameters](#input\_mysql\_osl\_standard\_parameters) | A list of DB parameter maps to apply for MySQL instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "max_connections",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "log_error_verbosity",<br>    "value": "2"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "innodb_log_file_size",<br>    "value": "629145600"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "innodb_change_buffering",<br>    "value": "none"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "innodb_io_capacity",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "tmp_table_size",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_heap_table_size",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "innodb_status_output_locks",<br>    "value": "1"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "thread_cache_size",<br>    "value": "18"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_allowed_packet",<br>    "value": "67108864"<br>  }<br>]</pre> | no |
| <a name="input_name"></a> [name](#input\_name) | The name of the DB parameter group | `string` | `""` | no |
| <a name="input_oracle_osl_standard_parameters"></a> [oracle\_osl\_standard\_parameters](#input\_oracle\_osl\_standard\_parameters) | A list of tuned/optimal OSL Standard DB parameter maps to apply for Oracle instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "sessions",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "undo_retention",<br>    "value": "43200"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "sqlnetora.default_sdu_size",<br>    "value": "65534"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "sqlnetora.recv_buf_size",<br>    "value": "65534"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "sqlnetora.send_buf_size",<br>    "value": "65534"<br>  }<br>]</pre> | no |
| <a name="input_parameters"></a> [parameters](#input\_parameters) | A list of DB parameter maps to apply | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = optional(string)<br>  }))</pre> | `[]` | no |
| <a name="input_postgres_aurora_osl_standard_parameters"></a> [postgres\_aurora\_osl\_standard\_parameters](#input\_postgres\_aurora\_osl\_standard\_parameters) | A list of tuned/optimal DB parameter maps to apply for PostgreSQL instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "immediate",<br>    "name": "maintenance_work_mem",<br>    "value": "262144"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "max_connections",<br>    "value": "1000"<br>  }<br>]</pre> | no |
| <a name="input_postgres_osl_standard_parameters"></a> [postgres\_osl\_standard\_parameters](#input\_postgres\_osl\_standard\_parameters) | A list of tuned/optimal DB parameter maps to apply for PostgreSQL instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "immediate",<br>    "name": "maintenance_work_mem",<br>    "value": "262144"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_wal_size",<br>    "value": "4096"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "min_wal_size",<br>    "value": "512"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "checkpoint_timeout",<br>    "value": "600"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "autovacuum_vacuum_scale_factor",<br>    "value": "0.1"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "autovacuum_vacuum_cost_limit",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "max_connections",<br>    "value": "1000"<br>  }<br>]</pre> | no |
| <a name="input_sqlserver_osl_standard_parameters"></a> [sqlserver\_osl\_standard\_parameters](#input\_sqlserver\_osl\_standard\_parameters) | A list of tuned/optimal OSL standard DB parameter maps to apply for SQL Server instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "immediate",<br>    "name": "max degree of parallelism",<br>    "value": "4"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "cost threshold for parallelism",<br>    "value": "50"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "optimize for ad hoc workloads",<br>    "value": "1"<br>  }<br>]</pre> | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A mapping of tags to assign to the resource | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_db_parameter_group_arn"></a> [db\_parameter\_group\_arn](#output\_db\_parameter\_group\_arn) | The ARN of the db parameter group |
| <a name="output_db_parameter_group_id"></a> [db\_parameter\_group\_id](#output\_db\_parameter\_group\_id) | The db parameter group id |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
