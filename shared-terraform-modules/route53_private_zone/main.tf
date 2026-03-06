resource "aws_route53_zone" "this" {
  name = var.zone_name

  vpc {
    vpc_id = var.vpc_id
  }

  comment = "Managed by Terraform"

  tags = var.tags
}

