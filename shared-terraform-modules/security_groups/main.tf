#------------------------------------------------------------------------------
# Security Groups
#------------------------------------------------------------------------------
resource "aws_security_group" "this" {
  for_each = var.security_groups

  name        = "${var.name_prefix}-${each.key}"
  description = each.value.description
  vpc_id      = var.vpc_id

  tags = merge(
    var.tags,
    {
      Name = "${var.name_prefix}-${each.key}"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}

#------------------------------------------------------------------------------
# Locals - Flatten rules for iteration
#------------------------------------------------------------------------------
locals {
  # Flatten ingress rules
  ingress_rules = flatten([
    for sg_name, sg in var.security_groups : [
      for rule_name, rule in coalesce(sg.ingress, {}) : {
        sg_name   = sg_name
        rule_name = rule_name
        rule      = rule
        rule_key  = "${sg_name}-ingress-${rule_name}"
      }
    ]
  ])

  # Flatten egress rules
  egress_rules = flatten([
    for sg_name, sg in var.security_groups : [
      for rule_name, rule in coalesce(sg.egress, {}) : {
        sg_name   = sg_name
        rule_name = rule_name
        rule      = rule
        rule_key  = "${sg_name}-egress-${rule_name}"
      }
    ]
  ])

  # Convert to maps for for_each
  ingress_rules_map = { for r in local.ingress_rules : r.rule_key => r }
  egress_rules_map  = { for r in local.egress_rules : r.rule_key => r }
}

#------------------------------------------------------------------------------
# Helper locals for rule resolution
#------------------------------------------------------------------------------
locals {
  # Resolve ingress rule values (merge with templates)
  ingress_resolved = {
    for key, item in local.ingress_rules_map : key => {
      sg_name   = item.sg_name
      rule_name = item.rule_name
      from_port = coalesce(
        item.rule.from_port,
        item.rule.port,
        try(var.security_group_rule_templates[item.rule.template_name].port, null)
      )
      to_port = coalesce(
        item.rule.to_port,
        item.rule.port,
        try(var.security_group_rule_templates[item.rule.template_name].port, null)
      )
      protocol = coalesce(
        item.rule.protocol != "tcp" ? item.rule.protocol : null,
        try(var.security_group_rule_templates[item.rule.template_name].protocol, null),
        "tcp"
      )
      cidr_blocks = length(item.rule.cidr_blocks) > 0 ? item.rule.cidr_blocks : (
        item.rule.template_name != null ? try(var.security_group_rule_templates[item.rule.template_name].cidr_blocks, []) : []
      )
      prefix_list_ids = length(item.rule.prefix_list_ids) > 0 ? item.rule.prefix_list_ids : (
        item.rule.template_name != null ? try(var.security_group_rule_templates[item.rule.template_name].prefix_list_ids, []) : []
      )
      self = item.rule.self == true ? true : (
        item.rule.template_name != null ? try(var.security_group_rule_templates[item.rule.template_name].self, false) : false
      )
      description = coalesce(
        item.rule.description != "" ? item.rule.description : null,
        try(var.security_group_rule_templates[item.rule.template_name].description, null),
        "Managed by Terraform"
      )
    }
  }

  # Resolve egress rule values (merge with templates)
  egress_resolved = {
    for key, item in local.egress_rules_map : key => {
      sg_name   = item.sg_name
      rule_name = item.rule_name
      from_port = coalesce(
        item.rule.from_port,
        item.rule.port,
        try(var.security_group_rule_templates[item.rule.template_name].port, null)
      )
      to_port = coalesce(
        item.rule.to_port,
        item.rule.port,
        try(var.security_group_rule_templates[item.rule.template_name].port, null)
      )
      protocol = coalesce(
        item.rule.protocol != "tcp" ? item.rule.protocol : null,
        try(var.security_group_rule_templates[item.rule.template_name].protocol, null),
        "tcp"
      )
      cidr_blocks = length(item.rule.cidr_blocks) > 0 ? item.rule.cidr_blocks : (
        item.rule.template_name != null ? try(var.security_group_rule_templates[item.rule.template_name].cidr_blocks, []) : []
      )
      prefix_list_ids = length(item.rule.prefix_list_ids) > 0 ? item.rule.prefix_list_ids : (
        item.rule.template_name != null ? try(var.security_group_rule_templates[item.rule.template_name].prefix_list_ids, []) : []
      )
      self = item.rule.self == true ? true : (
        item.rule.template_name != null ? try(var.security_group_rule_templates[item.rule.template_name].self, false) : false
      )
      description = coalesce(
        item.rule.description != "" ? item.rule.description : null,
        try(var.security_group_rule_templates[item.rule.template_name].description, null),
        "Managed by Terraform"
      )
    }
  }
}

#------------------------------------------------------------------------------
# Ingress Rules
#------------------------------------------------------------------------------
resource "aws_security_group_rule" "ingress" {
  for_each = local.ingress_resolved

  type              = "ingress"
  security_group_id = aws_security_group.this[each.value.sg_name].id

  from_port = each.value.from_port
  to_port   = each.value.to_port
  protocol  = each.value.protocol

  # These are mutually exclusive - only set one
  cidr_blocks     = each.value.self ? null : (length(each.value.cidr_blocks) > 0 ? each.value.cidr_blocks : null)
  prefix_list_ids = length(each.value.prefix_list_ids) > 0 ? each.value.prefix_list_ids : null
  self            = each.value.self ? true : null

  description = each.value.description
}

#------------------------------------------------------------------------------
# Egress Rules
#------------------------------------------------------------------------------
resource "aws_security_group_rule" "egress" {
  for_each = local.egress_resolved

  type              = "egress"
  security_group_id = aws_security_group.this[each.value.sg_name].id

  from_port = each.value.from_port
  to_port   = each.value.to_port
  protocol  = each.value.protocol

  # These are mutually exclusive - only set one
  cidr_blocks     = each.value.self ? null : (length(each.value.cidr_blocks) > 0 ? each.value.cidr_blocks : null)
  prefix_list_ids = length(each.value.prefix_list_ids) > 0 ? each.value.prefix_list_ids : null
  self            = each.value.self ? true : null

  description = each.value.description
}
