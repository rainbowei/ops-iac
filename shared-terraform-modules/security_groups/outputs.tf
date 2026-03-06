#------------------------------------------------------------------------------
# Security Groups Outputs
#------------------------------------------------------------------------------
output "security_groups" {
  description = "Map of security groups with their IDs and ARNs"
  value = {
    for name, sg in aws_security_group.this : name => {
      id   = sg.id
      arn  = sg.arn
      name = sg.name
    }
  }
}

output "security_group_ids" {
  description = "Map of security group names to IDs"
  value = {
    for name, sg in aws_security_group.this : name => sg.id
  }
}

output "security_group_arns" {
  description = "Map of security group names to ARNs"
  value = {
    for name, sg in aws_security_group.this : name => sg.arn
  }
}

