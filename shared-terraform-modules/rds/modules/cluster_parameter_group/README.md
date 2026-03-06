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
| [aws_rds_cluster_parameter_group.mysql](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/rds_cluster_parameter_group) | resource |
| [aws_rds_cluster_parameter_group.postgres](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/rds_cluster_parameter_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_cluster_parameters"></a> [cluster\_parameters](#input\_cluster\_parameters) | A list of DB parameter maps to apply | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = optional(string)<br>  }))</pre> | `[]` | no |
| <a name="input_create"></a> [create](#input\_create) | Whether to create this resource or not? | `bool` | `true` | no |
| <a name="input_description"></a> [description](#input\_description) | The description of the DB parameter group | `string` | `""` | no |
| <a name="input_family"></a> [family](#input\_family) | The child-level family of the DB parameter group | `string` | `null` | no |
| <a name="input_mysql_osl_standard_parameters"></a> [mysql\_osl\_standard\_parameters](#input\_mysql\_osl\_standard\_parameters) | A list of DB parameter maps to apply for MySQL instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "immediate",<br>    "name": "character_set_server",<br>    "value": "utf8mb4"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "character_set_client",<br>    "value": "utf8mb4"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "max_connections",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "log_error_verbosity",<br>    "value": "2"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "tmp_table_size",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_heap_table_size",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "innodb_status_output_locks",<br>    "value": "1"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "thread_cache_size",<br>    "value": "18"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "max_allowed_packet",<br>    "value": "67108864"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "event_scheduler",<br>    "value": "ON"<br>  }<br>]</pre> | no |
| <a name="input_name"></a> [name](#input\_name) | The name of the DB parameter group | `string` | `""` | no |
| <a name="input_parameters"></a> [parameters](#input\_parameters) | A list of DB parameter maps to apply | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = optional(string)<br>  }))</pre> | `[]` | no |
| <a name="input_postgres_osl_standard_parameters"></a> [postgres\_osl\_standard\_parameters](#input\_postgres\_osl\_standard\_parameters) | A list of tuned/optimal DB parameter maps to apply for PostgreSQL instances | <pre>list(object({<br>    name         = string<br>    value        = string<br>    apply_method = string<br>  }))</pre> | <pre>[<br>  {<br>    "apply_method": "immediate",<br>    "name": "maintenance_work_mem",<br>    "value": "262144"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "autovacuum_vacuum_scale_factor",<br>    "value": "0.1"<br>  },<br>  {<br>    "apply_method": "immediate",<br>    "name": "autovacuum_vacuum_cost_limit",<br>    "value": "1000"<br>  },<br>  {<br>    "apply_method": "pending-reboot",<br>    "name": "max_connections",<br>    "value": "1000"<br>  }<br>]</pre> | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A mapping of tags to assign to the resource | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_cluster_parameter_group_arn"></a> [cluster\_parameter\_group\_arn](#output\_cluster\_parameter\_group\_arn) | The ARN of the db parameter group |
| <a name="output_cluster_parameter_group_id"></a> [cluster\_parameter\_group\_id](#output\_cluster\_parameter\_group\_id) | The db parameter group id |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
