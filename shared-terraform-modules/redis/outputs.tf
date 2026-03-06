output "arn" {
  value       = aws_elasticache_replication_group.redis.arn
  description = "Redis cluster ARN"
}

output "id" {
  value       = aws_elasticache_replication_group.redis.id
  description = "Redis cluster ID"
}

output "port" {
  value       = aws_elasticache_replication_group.redis.port
  description = "Redis port"
}

output "engine_version_actual" {
  value       = aws_elasticache_replication_group.redis.engine_version_actual
  description = "The running version of the cache engine"
}

output "endpoint" {
  value       = aws_elasticache_replication_group.redis.configuration_endpoint_address
  description = "The address of the replication group configuration endpoint"
}

output "primary_endpoint" {
  value       = aws_elasticache_replication_group.redis.primary_endpoint_address
  description = "The address of the endpoint for the primary node in the replication group."
}

output "group_member_clusters" {
  value       = aws_elasticache_replication_group.redis.member_clusters
  description = "The identifiers of all the nodes that are part of this replication group."
}
