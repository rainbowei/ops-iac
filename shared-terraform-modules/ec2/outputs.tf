#------------------------------------------------------------------------------
# EC2 Instance Outputs
#------------------------------------------------------------------------------
output "instances" {
  description = "Map of all EC2 instances with their details"
  value = {
    for name, instance in aws_instance.this : name => {
      id                     = instance.id
      arn                    = instance.arn
      availability_zone      = instance.availability_zone
      private_ip             = instance.private_ip
      private_dns            = instance.private_dns
      public_ip              = instance.public_ip
      public_dns             = instance.public_dns
      instance_state         = instance.instance_state
      primary_network_interface_id = instance.primary_network_interface_id
    }
  }
}

output "instance_ids" {
  description = "Map of instance names to IDs"
  value = {
    for name, instance in aws_instance.this : name => instance.id
  }
}

output "private_ips" {
  description = "Map of instance names to private IPs"
  value = {
    for name, instance in aws_instance.this : name => instance.private_ip
  }
}

output "arns" {
  description = "Map of instance names to ARNs"
  value = {
    for name, instance in aws_instance.this : name => instance.arn
  }
}

#------------------------------------------------------------------------------
# Network Interface Outputs
#------------------------------------------------------------------------------
output "primary_network_interface_ids" {
  description = "Map of instance names to primary network interface IDs"
  value = {
    for name, eni in aws_network_interface.main : name => eni.id
  }
}

#------------------------------------------------------------------------------
# Single Instance Outputs (for backward compatibility when only one instance)
#------------------------------------------------------------------------------
output "id" {
  description = "ID of the first instance (for single-instance usage)"
  value       = length(aws_instance.this) > 0 ? values(aws_instance.this)[0].id : null
}

output "arn" {
  description = "ARN of the first instance (for single-instance usage)"
  value       = length(aws_instance.this) > 0 ? values(aws_instance.this)[0].arn : null
}

output "private_ip" {
  description = "Private IP of the first instance (for single-instance usage)"
  value       = length(aws_instance.this) > 0 ? values(aws_instance.this)[0].private_ip : null
}

output "public_ip" {
  description = "Public IP of the first instance (for single-instance usage)"
  value       = length(aws_instance.this) > 0 ? values(aws_instance.this)[0].public_ip : null
}

output "instance_state" {
  description = "Instance state of the first instance (for single-instance usage)"
  value       = length(aws_instance.this) > 0 ? values(aws_instance.this)[0].instance_state : null
}
