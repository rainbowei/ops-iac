data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

output "vpc_peering_connection_id" {
  description = "VPC peering connection ID (pcx-*)"
  value       = aws_vpc_peering_connection_accepter.this.id
}

output "vpc_peering_connection_arn" {
  description = "VPC peering connection ARN (constructed from ID for compatibility)"
  value = format(
    "arn:%s:ec2:%s:%s:vpc-peering-connection/%s",
    data.aws_partition.current.partition,
    data.aws_region.current.id,
    data.aws_caller_identity.current.account_id,
    aws_vpc_peering_connection.this.id
  )
}

