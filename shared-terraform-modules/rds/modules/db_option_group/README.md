# aws_db_option_group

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
| [aws_db_option_group.mysql](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_option_group) | resource |
| [aws_db_option_group.oracle](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_option_group) | resource |
| [aws_db_option_group.sqlserver](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/db_option_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_create"></a> [create](#input\_create) | Whether to create this resource or not? | `bool` | `true` | no |
| <a name="input_engine_name"></a> [engine\_name](#input\_engine\_name) | Specifies the name of the engine that this option group should be associated with | `string` | `null` | no |
| <a name="input_major_engine_version"></a> [major\_engine\_version](#input\_major\_engine\_version) | Specifies the major version of the engine that this option group should be associated with | `string` | `null` | no |
| <a name="input_mysql_osl_standard_options"></a> [mysql\_osl\_standard\_options](#input\_mysql\_osl\_standard\_options) | A list of DB options to apply for MySQL instances | `any` | <pre>[<br>  {<br>    "option_name": "MARIADB_AUDIT_PLUGIN",<br>    "option_settings": [<br>      {<br>        "name": "SERVER_AUDIT_EVENTS",<br>        "value": "CONNECT,QUERY_DDL"<br>      },<br>      {<br>        "name": "SERVER_AUDIT_FILE_ROTATIONS",<br>        "value": "35"<br>      }<br>    ]<br>  }<br>]</pre> | no |
| <a name="input_name"></a> [name](#input\_name) | The name of the option group | `string` | `""` | no |
| <a name="input_option_group_description"></a> [option\_group\_description](#input\_option\_group\_description) | The description of the option group | `string` | `""` | no |
| <a name="input_options"></a> [options](#input\_options) | A list of Options to apply | `any` | `[]` | no |
| <a name="input_oracle_osl_standard_options"></a> [oracle\_osl\_standard\_options](#input\_oracle\_osl\_standard\_options) | A list of DB options to apply for Oracle instances | `any` | <pre>[<br>  {<br>    "option_name": "STATSPACK"<br>  },<br>  {<br>    "option_name": "S3_INTEGRATION"<br>  }<br>]</pre> | no |
| <a name="input_sqlserver_osl_standard_options"></a> [sqlserver\_osl\_standard\_options](#input\_sqlserver\_osl\_standard\_options) | A list of DB options to apply for SQLServer instances | `any` | `[]` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A mapping of tags to assign to the resource | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Define maximum timeout for deletion of `aws_db_option_group` resource | `map(string)` | <pre>{<br>  "delete": "15m"<br>}</pre> | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_db_option_group_arn"></a> [db\_option\_group\_arn](#output\_db\_option\_group\_arn) | The ARN of the db option group |
| <a name="output_db_option_group_id"></a> [db\_option\_group\_id](#output\_db\_option\_group\_id) | The db option group id |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
