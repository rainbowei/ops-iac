# Security Groups Terraform Module

This module creates AWS Security Groups with flexible ingress and egress rules, supporting rule templates for reusability.

## Features

- Create multiple security groups with a single module call
- Define reusable rule templates
- Support for CIDR blocks, prefix lists, and self-referencing rules
- Flexible port configuration (single port or port range)

## Usage

```hcl
module "security_groups" {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/security_groups?ref=v1.0.15"

  name_prefix = "prod-app"
  vpc_id      = "vpc-12345678"

  # Define reusable rule templates
  security_group_rule_templates = {
    allow-https = {
      port        = 443
      cidr_blocks = ["10.0.0.0/8"]
      description = "Allow HTTPS from internal network"
    }
    allow-s3-prefix = {
      port            = 443
      prefix_list_ids = ["pl-12345678"]
      description     = "Allow S3 via prefix list"
    }
  }

  # Define security groups
  security_groups = {
    backend-app = {
      description = "Security group for backend application servers"
      ingress = {
        allow-alb = {
          port        = 8080
          cidr_blocks = ["10.0.1.0/24", "10.0.2.0/24"]
          description = "Allow ALB to access backend apps"
        }
      }
      egress = {
        allow-rds = {
          port        = 5432
          cidr_blocks = ["10.0.10.0/24"]
          description = "Allow access to RDS"
        }
        allow-https = {
          template_name = "allow-https"  # Use template
        }
      }
    }

    db = {
      description = "Security group for RDS databases"
      ingress = {
        allow-backend = {
          port        = 5432
          cidr_blocks = ["10.0.5.0/24"]
          description = "Allow backend to access PostgreSQL"
        }
      }
    }
  }

  tags = {
    Environment = "prod"
  }
}
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| name_prefix | Name prefix for security groups | `string` | n/a | yes |
| vpc_id | VPC ID where security groups will be created | `string` | n/a | yes |
| security_group_rule_templates | Map of reusable security group rule templates | `map(object)` | `{}` | no |
| security_groups | Map of security groups to create with their rules | `map(object)` | `{}` | no |
| tags | Tags to apply to all security groups | `map(string)` | `{}` | no |

### security_group_rule_templates

Each template can have:

| Attribute | Description | Type | Default |
|-----------|-------------|------|---------|
| port | Port number | `number` | required |
| protocol | Protocol (tcp, udp, icmp, -1 for all) | `string` | `"tcp"` |
| cidr_blocks | List of CIDR blocks | `list(string)` | `[]` |
| prefix_list_ids | List of prefix list IDs | `list(string)` | `[]` |
| self | Allow traffic from the same security group | `bool` | `false` |
| description | Rule description | `string` | `""` |

### security_groups

Each security group can have:

| Attribute | Description | Type | Default |
|-----------|-------------|------|---------|
| description | Security group description | `string` | `"Managed by Terraform"` |
| ingress | Map of ingress rules | `map(object)` | `{}` |
| egress | Map of egress rules | `map(object)` | `{}` |

Each rule (ingress/egress) can have:

| Attribute | Description | Type | Default |
|-----------|-------------|------|---------|
| port | Single port (sets both from_port and to_port) | `number` | optional |
| from_port | Start of port range | `number` | optional |
| to_port | End of port range | `number` | optional |
| protocol | Protocol | `string` | `"tcp"` |
| cidr_blocks | List of CIDR blocks | `list(string)` | `[]` |
| prefix_list_ids | List of prefix list IDs | `list(string)` | `[]` |
| self | Allow traffic from same security group | `bool` | `false` |
| description | Rule description | `string` | `""` |
| template_name | Name of template to use | `string` | optional |

## Outputs

| Name | Description |
|------|-------------|
| security_groups | Map of security groups with their IDs, ARNs, and names |
| security_group_ids | Map of security group names to IDs |
| security_group_arns | Map of security group names to ARNs |

## Examples

### Using Templates

```hcl
security_group_rule_templates = {
  allow-https = {
    port        = 443
    cidr_blocks = ["10.0.0.0/8"]
    description = "Allow HTTPS"
  }
}

security_groups = {
  web = {
    egress = {
      https-out = {
        template_name = "allow-https"  # Inherits port, cidr_blocks, description from template
      }
    }
  }
}
```

### Port Ranges

```hcl
security_groups = {
  app = {
    ingress = {
      ephemeral-ports = {
        from_port   = 32768
        to_port     = 65535
        cidr_blocks = ["10.0.0.0/8"]
        description = "Allow ephemeral ports"
      }
    }
  }
}
```

### Self-Referencing

```hcl
security_groups = {
  cluster = {
    ingress = {
      cluster-internal = {
        port        = 9092
        self        = true
        description = "Allow cluster internal traffic"
      }
    }
  }
}
```

