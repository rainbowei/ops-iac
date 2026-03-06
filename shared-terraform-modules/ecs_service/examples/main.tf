# ECS Service without any Elastic Load Balancer
module "ecs_service" {
  source = "../ecs_service"

  name_prefix                   = "example"
  vpc_id                        = "vpc-00000000"
  ecs_cluster_arn               = "arn:aws:ecs:ap-southeast-1:000000000000:cluster/example"
  task_definition_arn           = "arn:aws:ecs:ap-southeast-1:000000000000:task-definition/example-td:105"
  private_subnets               = ["subnet-1-mock", "subnet-2-mock", "subnet-3-mock"]
  container_name                = "example"
  desired_count                 = 1
  ecs_cluster_name              = "example"
  lb_enabled                    = false
  force_new_deployment          = false
  tasks_egress_cidr             = ["192.168.0.0/24", "192.168.1.0/24"]
  tasks_egress_prefix_list_ids  = ["pl-00000000"]
  service_registry_namespace_id = "ns-example"
  launch_type                   = "EC2"

  autoscaling = {
    min_capacity = 1
    max_capacity = 2
    policy = {
      cpu = {
        target_value = 80
      }
      memory = {
        target_value       = 90
        disable_scale_in   = false
        scale_in_cooldown  = 60
        scale_out_cooldown = 60
      }
    }
  }
}

# ECS Service with an Application Load Balancer
module "ecs_service" {
  source = "../ecs_service"

  name_prefix          = "example"
  vpc_id               = "vpc-00000000"
  ecs_cluster_arn      = "arn:aws:ecs:ap-southeast-1:000000000000:cluster/example"
  task_definition_arn  = "arn:aws:ecs:ap-southeast-1:000000000000:task-definition/example-td:105"
  private_subnets      = ["subnet-1-mock", "subnet-2-mock", "subnet-3-mock"]
  container_name       = "example"
  desired_count        = 1
  ecs_cluster_name     = "example"
  assign_public_ip     = false
  force_new_deployment = false

  # Load Balancer Configuration
  lb_enabled                          = true
  lb_type                             = "application"
  lb_internal                         = true
  lb_enable_deletion_protection       = true
  lb_enable_cross_zone_load_balancing = true
  lb_http_ports = {
    currency = {
      type              = "forward"
      listener_port     = 80
      target_group_port = 80
    }
  }
  lb_https_ports = {
    currency = {
      type              = "forward"
      listener_port     = 443
      target_group_port = 443
    }
  }

  tasks_egress_cidr             = ["192.168.0.0/24", "192.168.1.0/24"]
  lb_egress_cidr                = ["192.168.0.0/24", "192.168.1.0/24"]
  tasks_egress_prefix_list_ids  = ["pl-00000000"]
  service_registry_namespace_id = "ns-example"
  launch_type                   = "EC2"

  autoscaling = {
    min_capacity = 1
    max_capacity = 2
    policy = {
      cpu = {
        target_value = 80
      }
      memory = {
        target_value       = 90
        disable_scale_in   = false
        scale_in_cooldown  = 60
        scale_out_cooldown = 60
      }
    }
  }
}

# ECS Service with a Network Load Balancer
module "ecs_service" {
  source = "../ecs_service"

  name_prefix          = "example"
  vpc_id               = "vpc-00000000"
  ecs_cluster_arn      = "arn:aws:ecs:ap-southeast-1:000000000000:cluster/example"
  task_definition_arn  = "arn:aws:ecs:ap-southeast-1:000000000000:task-definition/example-td:105"
  private_subnets      = ["subnet-1-mock", "subnet-2-mock", "subnet-3-mock"]
  container_name       = "example"
  desired_count        = 1
  ecs_cluster_name     = "example"
  assign_public_ip     = false
  force_new_deployment = false

  # Load Balancer Configuration
  lb_enabled                          = true
  lb_type                             = "network"
  lb_internal                         = true
  lb_connection_termination           = false
  lb_enable_deletion_protection       = true
  lb_enable_cross_zone_load_balancing = true
  # Assuming you want a TCP based Listener on the NLB and target port is 8080
  lb_tcp_ports = {
    currency = {
      listener_port         = 8080
      target_group_port     = 8080
      target_group_protocol = "TCP"
    }
  }
  # Optional here if you want a TLS Listener on the NLB and target port 8080 as TCP
  lb_tls_ports = {
    currency = {
      listener_port         = 443
      target_group_port     = 8080
      target_group_protocol = "TCP"
    }
  }

  tasks_egress_cidr             = ["192.168.0.0/24", "192.168.1.0/24"]
  tasks_egress_prefix_list_ids  = ["pl-00000000"]
  service_registry_namespace_id = "ns-example"
  launch_type                   = "EC2"

  autoscaling = {
    min_capacity = 1
    max_capacity = 2
    policy = {
      cpu = {
        target_value = 80
      }
      memory = {
        target_value       = 90
        disable_scale_in   = false
        scale_in_cooldown  = 60
        scale_out_cooldown = 60
      }
    }
  }
}

# ECS Service with a existing Target Group
module "ecs_service" {
  source = "../ecs_service"

  name_prefix          = "example"
  vpc_id               = "vpc-00000000"
  ecs_cluster_arn      = "arn:aws:ecs:ap-southeast-1:000000000000:cluster/example"
  task_definition_arn  = "arn:aws:ecs:ap-southeast-1:000000000000:task-definition/example-td:105"
  private_subnets      = ["subnet-1-mock", "subnet-2-mock", "subnet-3-mock"]
  container_name       = "example"
  desired_count        = 1
  ecs_cluster_name     = "example"
  assign_public_ip     = false
  force_new_deployment = false

  # Load Balancer Configuration (must be false to avoid LB and TG creation)
  lb_enabled = false

  # Existing Target Group Configuration
  existing_target_groups = {
    target_group_1 = {
      arn  = "arn:aws:elasticloadbalancing:ap-southeast-1:000000000000:targetgroup/example-target-group-1/0000000000000000"
      port = 443
    }
    target_group_2 = {
      arn  = "arn:aws:elasticloadbalancing:ap-southeast-1:000000000000:targetgroup/example-target-group-2/0000000000000000"
      port = 443
    }
  }

  tasks_egress_cidr             = ["192.168.0.0/24", "192.168.1.0/24"]
  tasks_egress_prefix_list_ids  = ["pl-00000000"]
  service_registry_namespace_id = "ns-example"
  launch_type                   = "EC2"

  autoscaling = {
    min_capacity = 1
    max_capacity = 2
    policy = {
      cpu = {
        target_value = 80
      }
      memory = {
        target_value       = 90
        disable_scale_in   = false
        scale_in_cooldown  = 60
        scale_out_cooldown = 60
      }
    }
  }
}
