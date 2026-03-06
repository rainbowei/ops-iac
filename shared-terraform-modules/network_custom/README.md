# Network Module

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
| [aws_route.routes](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/route) | resource |
| [aws_route_table.route_tables](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/route_table) | resource |
| [aws_route_table_association.route_table_associations](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/route_table_association) | resource |
| [aws_subnet.subnets](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/subnet) | resource |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/5.34.0/docs/resources/vpc) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_availability_zones"></a> [availability\_zones](#input\_availability\_zones) | The map of objects representing subnets CIDR information in AZ | <pre>map(<br>    object({<br>      subnets = optional(map(object({<br>        cidr      = string<br>        is_public = optional(bool, false)<br>        tags      = optional(map(string))<br>        routes = optional(list(object({<br>          cidr_block                = string<br>          carrier_gateway_id        = optional(string)<br>          core_network_arn          = optional(string)<br>          egress_only_gateway_id    = optional(string)<br>          gateway_id                = optional(string)<br>          local_gateway_id          = optional(string)<br>          nat_gateway_id            = optional(string)<br>          network_interface_id      = optional(string)<br>          transit_gateway_id        = optional(string)<br>          vpc_endpoint_id           = optional(string)<br>          vpc_peering_connection_id = optional(string)<br>        })), [])<br>      })), {})<br>    })<br>  )</pre> | n/a | yes |
| <a name="input_name_prefix"></a> [name\_prefix](#input\_name\_prefix) | Name prefix for resources on AWS | `string` | n/a | yes |
| <a name="input_shared_routes"></a> [shared\_routes](#input\_shared\_routes) | When var.use\_shared\_route\_table is true, subnets with the same name share a routing table and the same routing rules | <pre>map(list(object({<br>    cidr_block                = string<br>    carrier_gateway_id        = optional(string)<br>    core_network_arn          = optional(string)<br>    egress_only_gateway_id    = optional(string)<br>    gateway_id                = optional(string)<br>    local_gateway_id          = optional(string)<br>    nat_gateway_id            = optional(string)<br>    network_interface_id      = optional(string)<br>    transit_gateway_id        = optional(string)<br>    vpc_endpoint_id           = optional(string)<br>    vpc_peering_connection_id = optional(string)<br>  })))</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to use for resources that support them. | `map(any)` | `{}` | no |
| <a name="input_use_shared_route_table"></a> [use\_shared\_route\_table](#input\_use\_shared\_route\_table) | If true, subnets with the same name in different AZs will share the same route table. Otherwise, each subnet will have its own route table. | `bool` | `false` | no |
| <a name="input_vpc_cidr_block"></a> [vpc\_cidr\_block](#input\_vpc\_cidr\_block) | VPC CIDR Block | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_all_route_table_ids"></a> [all\_route\_table\_ids](#output\_all\_route\_table\_ids) | ID of the Route Table used on Private networks |
| <a name="output_all_route_table_ids_full"></a> [all\_route\_table\_ids\_full](#output\_all\_route\_table\_ids\_full) | Route Table IDs for private VPC |
| <a name="output_availability_zones"></a> [availability\_zones](#output\_availability\_zones) | List of availability zones used by subnets |
| <a name="output_private_subnet_cidr_blocks"></a> [private\_subnet\_cidr\_blocks](#output\_private\_subnet\_cidr\_blocks) | Subnet CIDR blocks for the private subnets |
| <a name="output_private_subnet_cidr_blocks_full"></a> [private\_subnet\_cidr\_blocks\_full](#output\_private\_subnet\_cidr\_blocks\_full) | Map with the Private Subnets IDs grouped by private subnete name and availability zones |
| <a name="output_private_subnet_cidr_blocks_group"></a> [private\_subnet\_cidr\_blocks\_group](#output\_private\_subnet\_cidr\_blocks\_group) | Map with the Private Subnets CIDR blocks grouped by private subnet name |
| <a name="output_private_subnets"></a> [private\_subnets](#output\_private\_subnets) | Map with the Private Subnets IDs grouped by private subnete name |
| <a name="output_private_subnets_full"></a> [private\_subnets\_full](#output\_private\_subnets\_full) | Map with the Private Subnets IDs grouped by private subnete name and availability zones |
| <a name="output_private_subnets_ids"></a> [private\_subnets\_ids](#output\_private\_subnets\_ids) | List with the Private Subnets IDs |
| <a name="output_public_subnet_cidr_blocks"></a> [public\_subnet\_cidr\_blocks](#output\_public\_subnet\_cidr\_blocks) | CIDR blocks for the public subnets |
| <a name="output_public_subnet_cidr_blocks_full"></a> [public\_subnet\_cidr\_blocks\_full](#output\_public\_subnet\_cidr\_blocks\_full) | Map with the Private Subnets IDs grouped by private subnete name and availability zones |
| <a name="output_public_subnet_cidr_blocks_group"></a> [public\_subnet\_cidr\_blocks\_group](#output\_public\_subnet\_cidr\_blocks\_group) | Map with the Private Subnets CIDR blocks grouped by private subnet name |
| <a name="output_public_subnet_ids"></a> [public\_subnet\_ids](#output\_public\_subnet\_ids) | List of public subnet IDs where 'is\_public' is set to true. |
| <a name="output_public_subnets"></a> [public\_subnets](#output\_public\_subnets) | Map with the Private Subnets IDs grouped by private subnete name |
| <a name="output_public_subnets_ids_full"></a> [public\_subnets\_ids\_full](#output\_public\_subnets\_ids\_full) | Map of public subnet IDs grouped by availability zone where 'is\_public' is set to true. |
| <a name="output_vpc_cidr_block"></a> [vpc\_cidr\_block](#output\_vpc\_cidr\_block) | The CIDR block of the VPC |
| <a name="output_vpc_id"></a> [vpc\_id](#output\_vpc\_id) | The ID of the VPC |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
