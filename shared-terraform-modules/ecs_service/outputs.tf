# AWS ECS SERVICE

output "aws_ecs_service_service_id" {
  description = "The Amazon Resource Name (ARN) that identifies the service."
  value       = aws_ecs_service.default.id
}

output "aws_ecs_service_service_name" {
  description = "The name of the service."
  value       = aws_ecs_service.default.name
}

output "aws_ecs_service_service_cluster" {
  description = "The Amazon Resource Name (ARN) of cluster which the service runs on."
  value       = aws_ecs_service.default.cluster
}

output "aws_ecs_service_service_desired_count" {
  description = "The number of instances of the task definition"
  value       = aws_ecs_service.default.desired_count
}

output "name_prefix" {
  description = "Name prefix for ECS service"
  value       = var.name_prefix
}

# AWS ECS TASK SECURITY GROUPS

output "ecs_tasks_sg_id" {
  description = "$${var.name_prefix} ECS Tasks Security Group - The ID of the security group"
  value       = aws_security_group.ecs_tasks_sg.id
}

output "ecs_tasks_sg_arn" {
  description = "$${var.name_prefix} ECS Tasks Security Group - The ARN of the security group"
  value       = aws_security_group.ecs_tasks_sg.arn
}

output "ecs_tasks_sg_name" {
  description = "$${var.name_prefix} ECS Tasks Security Group - The name of the security group"
  value       = aws_security_group.ecs_tasks_sg.name
}

output "ecs_tasks_sg_description" {
  description = "$${var.name_prefix} ECS Tasks Security Group - The description of the security group"
  value       = aws_security_group.ecs_tasks_sg.description
}

# AWS APPLICATION LOAD BALANCER

output "aws_lb_lb_id" {
  description = "The ARN of the load balancer (matches arn)."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_lb_lb_id : null
}

output "aws_lb_lb_arn" {
  description = "The ARN of the load balancer (matches id)."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_lb_lb_arn : null
}

output "aws_lb_lb_arn_suffix" {
  description = "The ARN suffix for use with CloudWatch Metrics."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_lb_lb_arn_suffix : null
}

output "aws_lb_lb_dns_name" {
  description = "The DNS name of the load balancer."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_lb_lb_dns_name : null
}

output "aws_lb_lb_zone_id" {
  description = "The canonical hosted zone ID of the load balancer (to be used in a Route 53 Alias record)."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_lb_lb_zone_id : null
}

# AWS NETWORK LOAD BALANCER

output "aws_lb_nlb_id" {
  description = "The ARN of the load balancer (matches arn)."
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].aws_lb_nlb_id : null
}

output "aws_lb_nlb_arn" {
  description = "The ARN of the load balancer (matches id)."
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].aws_lb_nlb_arn : null
}

output "aws_lb_nlb_arn_suffix" {
  description = "The ARN suffix for use with CloudWatch Metrics."
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].aws_lb_nlb_arn_suffix : null
}

output "aws_lb_nlb_dns_name" {
  description = "The DNS name of the load balancer."
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].aws_lb_nlb_dns_name : null
}

output "aws_lb_nlb_zone_id" {
  description = "The canonical hosted zone ID of the load balancer (to be used in a Route 53 Alias record)."
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].aws_lb_nlb_zone_id : null
}

# ACCESS CONTROL TO APPLICATION LOAD BALANCER

output "aws_security_group_lb_access_sg_id" {
  description = "The ID of the security group for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_id : null
}

output "aws_security_group_lb_access_sg_arn" {
  description = "The ARN of the security group for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_arn : null
}

output "aws_security_group_lb_access_sg_vpc_id" {
  description = "The VPC ID."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_vpc_id : null
}

output "aws_security_group_lb_access_sg_owner_id" {
  description = "The owner ID."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_owner_id : null
}

output "aws_security_group_lb_access_sg_name" {
  description = "The name of the security group for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_name : null
}

output "aws_security_group_lb_access_sg_description" {
  description = "The description of the security group for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_description : null
}

output "aws_security_group_lb_access_sg_ingress" {
  description = "The ingress rules of the security group for ALB."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_ingress : null
}

output "aws_security_group_lb_access_sg_egress" {
  description = "The egress rules of the security group for ALB."
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].aws_security_group_lb_access_sg_egress : null
}

# AWS APPLICATION LOAD BALANCER - Target Groups

output "lb_http_tgs_ids" {
  description = "List of HTTP Target Groups IDs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_http_tgs_ids : null
}

output "lb_http_tgs_arns" {
  description = "List of HTTP Target Groups ARNs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_http_tgs_arns : null
}

output "lb_http_tgs_names" {
  description = "List of HTTP Target Groups Names for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_http_tgs_names : null
}

output "lb_https_tgs_ids" {
  description = "List of HTTPS Target Groups IDs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_https_tgs_ids : null
}

output "lb_https_tgs_arns" {
  description = "List of HTTPS Target Groups ARNs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_https_tgs_arns : null
}

output "lb_https_tgs_names" {
  description = "List of HTTPS Target Groups Names for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_https_tgs_names : null
}

# AWS NETWORK LOAD BALANCER - Target Groups

output "lb_tcp_tgs_ids" {
  description = "List of TCP Target Groups IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_tgs_ids : null
}

output "lb_tcp_tgs_arns" {
  description = "List of TCP Target Groups ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_tgs_arns : null
}

output "lb_tcp_tgs_names" {
  description = "List of TCP Target Groups Names for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_tgs_names : null
}

output "lb_udp_tgs_ids" {
  description = "List of UDP Target Groups IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_udp_tgs_ids : null
}

output "lb_udp_tgs_arns" {
  description = "List of UDP Target Groups ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_udp_tgs_arns : null
}

output "lb_udp_tgs_names" {
  description = "List of UDP Target Groups Names for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_udp_tgs_names : null
}

output "lb_tcp_udp_tgs_ids" {
  description = "List of TCP_UDP Target Groups IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_udp_tgs_ids : null
}

output "lb_tcp_udp_tgs_arns" {
  description = "List of TCP_UDP Target Groups ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_udp_tgs_arns : null
}

output "lb_tcp_udp_tgs_names" {
  description = "List of TCP_UDP Target Groups Names for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_udp_tgs_names : null
}

output "lb_tls_tgs_ids" {
  description = "List of TLS Target Groups IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tls_tgs_ids : null
}

output "lb_tls_tgs_arns" {
  description = "List of TLS Target Groups ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tls_tgs_arns : null
}

output "lb_tls_tgs_names" {
  description = "List of TLS Target Groups Names for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tls_tgs_names : null
}

# AWS APPLICATION LOAD BALANCER - Listeners

output "lb_http_listeners_ids" {
  description = "List of HTTP Listeners IDs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_http_listeners_ids : null
}

output "lb_http_listeners_arns" {
  description = "List of HTTP Listeners ARNs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_http_listeners_arns : null
}

output "lb_https_listeners_ids" {
  description = "List of HTTPS Listeners IDs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_https_listeners_ids : null
}

output "lb_https_listeners_arns" {
  description = "List of HTTPS Listeners ARNs for ALB"
  value       = length(module.ecs_alb) > 0 ? module.ecs_alb["ALB"].lb_https_listeners_arns : null
}

# AWS NETWORK LOAD BALANCER - Listeners

output "lb_tcp_listeners_ids" {
  description = "List of TCP Listeners IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_listeners_ids : null
}

output "lb_tcp_listeners_arns" {
  description = "List of TCP Listeners ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_listeners_arns : null
}

output "lb_udp_listeners_ids" {
  description = "List of UDP Listeners IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_udp_listeners_ids : null
}

output "lb_udp_listeners_arns" {
  description = "List of UDP Listeners ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_udp_listeners_arns : null
}

output "lb_tcp_udp_listeners_ids" {
  description = "List of TCP_UDP Listeners IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_udp_listeners_ids : null
}

output "lb_tcp_udp_listeners_arns" {
  description = "List of TCP_UDP Listeners ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tcp_udp_listeners_arns : null
}

output "lb_tls_listeners_ids" {
  description = "List of TLS Listeners IDs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tls_listeners_ids : null
}

output "lb_tls_listeners_arns" {
  description = "List of TLS Listeners ARNs for NLB"
  value       = length(module.ecs_nlb) > 0 ? module.ecs_nlb["NLB"].lb_tls_listeners_arns : null
}
