# AWS MSK (Managed Streaming for Apache Kafka) Terraform Module

This module creates an Amazon MSK cluster with configurable settings.

## Features

- Creates MSK cluster with customizable broker configuration
- Supports TLS encryption in transit and at rest
- Configurable CloudWatch and S3 logging
- Custom Kafka configuration settings
- Enhanced monitoring support

## Usage

```hcl
module "msk" {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/msk?ref=v1.0.0"

  name_prefix            = "my-kafka-cluster"
  kafka_version          = "3.5.1"
  number_of_broker_nodes = 3
  broker_instance_type   = "kafka.t3.small"
  ebs_volume_size        = 100

  subnet_ids         = ["subnet-xxx", "subnet-yyy", "subnet-zzz"]
  vpc_id             = "vpc-xxx"
  security_group_ids = ["sg-xxx"]

  tags = {
    Environment = "prod"
    Project     = "my-project"
  }
}
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| name_prefix | MSK cluster name prefix | string | n/a | yes |
| kafka_version | Kafka version | string | "3.5.1" | no |
| number_of_broker_nodes | Total number of broker nodes | number | 3 | no |
| broker_instance_type | Kafka broker instance type | string | "kafka.t3.small" | no |
| ebs_volume_size | EBS volume size in GiB | number | 100 | no |
| subnet_ids | List of subnet IDs | list(string) | n/a | yes |
| vpc_id | VPC ID | string | n/a | yes |
| security_group_ids | List of security group IDs | list(string) | [] | no |
| client_broker_encryption | Encryption for client-broker communication | string | "TLS" | no |
| enhanced_monitoring | CloudWatch monitoring level | string | "DEFAULT" | no |
| cloudwatch_logs_enabled | Enable CloudWatch logging | bool | true | no |
| auto_create_topics_enable | Enable auto topic creation | bool | true | no |
| default_replication_factor | Default replication factor | number | 3 | no |
| min_insync_replicas | Minimum in-sync replicas | number | 2 | no |
| num_partitions | Default partitions for new topics | number | 3 | no |
| log_retention_hours | Log retention in hours | number | 168 | no |
| tags | Tags for resources | map(string) | {} | no |

## Outputs

| Name | Description |
|------|-------------|
| cluster_arn | ARN of the MSK cluster |
| cluster_name | Name of the MSK cluster |
| bootstrap_brokers | Plaintext connection endpoints |
| bootstrap_brokers_tls | TLS connection endpoints |
| zookeeper_connect_string | Zookeeper connection string |
| configuration_arn | ARN of the MSK configuration |

