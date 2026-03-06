output "route_ids" {
  description = "Created route IDs"
  value       = { for k, v in aws_route.this : k => v.id }
}

