# alb_internal

Internal Application Load Balancer (ALB) with a single listener and target group.

Typical usage:
- Place ALB into **private subnets**.
- Point it to a private service host (e.g., Jumpserver) via `target_type="instance"` and `targets=[instance_id]`.

