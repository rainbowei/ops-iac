locals {
  role_name             = coalesce(var.role_name, "${var.name_prefix}-role")
  policy_name           = coalesce(var.policy_name, "${var.name_prefix}-policy")
  instance_profile_name = coalesce(var.instance_profile_name, "${var.name_prefix}-profile")
}

data "aws_iam_policy_document" "assume_role_ec2" {
  statement {
    effect = "Allow"
    actions = [
      "sts:AssumeRole",
    ]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = local.role_name
  assume_role_policy = data.aws_iam_policy_document.assume_role_ec2.json
  tags               = var.tags
}

resource "aws_iam_policy" "this" {
  count  = var.policy_json != null ? 1 : 0
  name   = local.policy_name
  policy = var.policy_json
  tags   = var.tags
}

resource "aws_iam_role_policy_attachment" "custom" {
  count      = var.policy_json != null ? 1 : 0
  role       = aws_iam_role.this.name
  policy_arn = aws_iam_policy.this[0].arn
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = toset(var.managed_policy_arns)
  role     = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_iam_instance_profile" "this" {
  name = local.instance_profile_name
  role = aws_iam_role.this.name
  tags = var.tags
}

