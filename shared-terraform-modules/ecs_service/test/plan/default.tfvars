name_prefix                    = "example"
vpc_id                         = "vpc-00000000"
ecs_cluster_arn                = "arn:aws:ecs:ap-southeast-1:000000000000:cluster/example"
task_definition_arn            = "arn:aws:ecs:ap-southeast-1:000000000000:task-definition/example-td:105"
private_subnets                = ["subnet-1-mock", "subnet-2-mock", "subnet-3-mock"]
container_name                 = "example"
desired_count                  = 1
ecs_cluster_name               = "example"
lb_enabled                     = false
force_new_deployment           = false
ignore_task_definition_changes = true
tasks_egress_cidr              = ["192.168.0.0/24", "192.168.1.0/24"]
tasks_egress_prefix_list_ids   = ["pl-00000000"]
service_registry_namespace_id  = "ns-example"
launch_type                    = "EC2"

existing_target_groups = {
  target_group = {
    arn  = "arn:aws:elasticloadbalancing:ap-southeast-1:000000000000:targetgroup/example-target-group/0000000000000000"
    port = 443
  }
}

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
