resource "aws_ecr_repository" "this" {
  for_each = var.repositories

  name                 = each.value.name
  image_tag_mutability = each.value.image_tag_mutability
  force_delete         = each.value.force_delete

  image_scanning_configuration {
    scan_on_push = each.value.scan_on_push
  }

  dynamic "encryption_configuration" {
    for_each = each.value.encryption_type != null ? [1] : []
    content {
      encryption_type = each.value.encryption_type
      kms_key         = try(each.value.kms_key_arn, null)
    }
  }

  tags = merge(var.tags, try(each.value.tags, {}))
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each = {
    for k, v in var.repositories : k => v
    if try(v.lifecycle_policy_json, null) != null
  }

  repository = aws_ecr_repository.this[each.key].name
  policy     = each.value.lifecycle_policy_json
}

