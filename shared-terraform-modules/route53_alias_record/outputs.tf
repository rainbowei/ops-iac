output "fqdn" {
  description = "Created record FQDN."
  value       = aws_route53_record.this.fqdn
}

