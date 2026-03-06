#------------------------------------------------------------------------------
# Locals
#------------------------------------------------------------------------------
locals {
  # Merge common settings with per-instance settings
  instances = {
    for name, config in var.instances : name => {
      full_name                    = var.name_prefix != "" ? "${var.name_prefix}-${name}" : name
      ami                          = config.ami != null ? config.ami : var.common_ami
      instance_type                = config.instance_type != null ? config.instance_type : var.common_instance_type
      availability_zone            = config.availability_zone
      subnet_id                    = config.subnet_id
      vpc_security_group_ids       = length(coalesce(config.vpc_security_group_ids, [])) > 0 ? config.vpc_security_group_ids : var.common_vpc_security_group_ids
      private_ip                   = config.private_ip
      secondary_private_ips        = config.secondary_private_ips
      key_name                     = config.key_name != null ? config.key_name : var.common_key_name
      iam_instance_profile         = config.iam_instance_profile != null ? config.iam_instance_profile : var.common_iam_instance_profile
      user_data                    = config.user_data != null ? config.user_data : var.common_user_data
      user_data_base64             = config.user_data_base64 != null ? config.user_data_base64 : var.common_user_data_base64
      monitoring                   = config.monitoring
      ebs_optimized                = config.ebs_optimized
      disable_api_termination      = config.disable_api_termination
      hibernation                  = config.hibernation
      associate_public_ip_address  = config.associate_public_ip_address
      cpu_core_count               = config.cpu_core_count
      cpu_threads_per_core         = config.cpu_threads_per_core
      cpu_credits                  = config.cpu_credits
      root_block_device            = config.root_block_device
      ebs_block_devices            = config.ebs_block_devices
      extra_ebs_volumes            = config.extra_ebs_volumes
      additional_network_interface = config.additional_network_interface
      tags                         = merge(var.common_tags, config.tags)
      is_t_instance_type           = replace(coalesce(config.instance_type, var.common_instance_type), "/^t(2|3|3a){1}\\..*$/", "1") == "1"
    }
  }
}

#------------------------------------------------------------------------------
# Derived tags (for JumpServer directory mapping)
#------------------------------------------------------------------------------
data "aws_subnet" "selected" {
  for_each = local.instances
  id       = each.value.subnet_id
}

locals {
  derived_tags = {
    for k, inst in local.instances : k => (
      # Derive from subnet tag:Name (e.g. prod-ops-private-devops01-1a)
      # Rules (as per Samson's desired mapping):
      # - jp-dir: VPC name without "prod-" (prod-ops -> ops, prod-soso -> soso)
      # - subnet: devops01/devops02/backend/bigdata/shared/unknown
      # - jp-subdir: ops-01/ops-02/backend/bigdata/shared/unknown
      #
      # If users explicitly set these tags in common_tags/config.tags, their values will win
      # because we merge derived_tags first, then user tags.
      #
      # Note: if subnet tag:Name is missing, we fall back to unknown.
      {
        "jp-dir" = (
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "prod-ops") ? "ops" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "prod-soso") ? "soso" :
          "unknown"
        )
        "subnet" = (
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "devops01") ? "devops01" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "devops02") ? "devops02" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "backend") ? "backend" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "bigdata") ? "bigdata" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "shared") ? "shared" :
          "unknown"
        )
        "jp-subdir" = (
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "devops01") ? "ops-01" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "devops02") ? "ops-02" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "backend") ? "backend" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "bigdata") ? "bigdata" :
          strcontains(lower(try(data.aws_subnet.selected[k].tags["Name"], "")), "shared") ? "shared" :
          "unknown"
        )
      }
    )
  }
}

#------------------------------------------------------------------------------
# Primary Network Interface
#------------------------------------------------------------------------------
resource "aws_network_interface" "main" {
  for_each = local.instances

  subnet_id               = each.value.subnet_id
  security_groups         = each.value.vpc_security_group_ids
  private_ip_list_enabled = true
  private_ip_list         = each.value.private_ip != null ? concat([each.value.private_ip], each.value.secondary_private_ips) : null
  description             = "${each.value.full_name}-main ENI"
  tags                    = merge(local.derived_tags[each.key], each.value.tags, { Name = "${each.value.full_name}-main" })
}

#------------------------------------------------------------------------------
# EC2 Instances
#------------------------------------------------------------------------------
resource "aws_instance" "this" {
  for_each = local.instances

  ami                         = each.value.ami
  instance_type               = each.value.instance_type
  cpu_core_count              = each.value.cpu_core_count
  cpu_threads_per_core        = each.value.cpu_threads_per_core
  user_data                   = each.value.user_data
  user_data_base64            = each.value.user_data_base64
  user_data_replace_on_change = var.user_data_replace_on_change
  hibernation                 = each.value.hibernation

  availability_zone = each.value.availability_zone

  key_name             = each.value.key_name
  monitoring           = each.value.monitoring
  get_password_data    = false
  iam_instance_profile = each.value.iam_instance_profile

  associate_public_ip_address = each.value.associate_public_ip_address

  ebs_optimized = each.value.ebs_optimized

  dynamic "root_block_device" {
    for_each = each.value.root_block_device
    content {
      delete_on_termination = lookup(root_block_device.value, "delete_on_termination", null)
      encrypted             = true
      iops                  = lookup(root_block_device.value, "iops", null)
      kms_key_id            = lookup(root_block_device.value, "kms_key_id", null)
      volume_size           = lookup(root_block_device.value, "volume_size", null)
      volume_type           = lookup(root_block_device.value, "volume_type", null)
      throughput            = lookup(root_block_device.value, "throughput", null)
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = var.metadata_http_put_response_hop_limit
    instance_metadata_tags      = "enabled"
  }

  network_interface {
    device_index         = 0
    network_interface_id = aws_network_interface.main[each.key].id
  }

  disable_api_termination              = each.value.disable_api_termination
  instance_initiated_shutdown_behavior = null

  dynamic "credit_specification" {
    for_each = each.value.is_t_instance_type ? [1] : []
    content {
      cpu_credits = each.value.cpu_credits
    }
  }

  tags = merge(local.derived_tags[each.key], each.value.tags, { Name = each.value.full_name })

  volume_tags = var.enable_volume_tags ? merge({ "Name" = each.value.full_name }, local.derived_tags[each.key], each.value.tags) : null
}

#------------------------------------------------------------------------------
# Additional Network Interfaces
#------------------------------------------------------------------------------
locals {
  additional_enis = flatten([
    for instance_name, instance in local.instances : [
      for eni_name, eni in instance.additional_network_interface : {
        key             = "${instance_name}-${eni_name}"
        instance_name   = instance_name
        eni_name        = eni_name
        subnet_id       = eni.subnet_id
        security_groups = eni.security_groups
        private_ips     = eni.private_ips
        device_index    = eni.device_index
        full_name       = instance.full_name
        tags            = instance.tags
      }
    ]
  ])
  additional_enis_map = { for eni in local.additional_enis : eni.key => eni }
}

resource "aws_network_interface" "additional" {
  for_each = local.additional_enis_map

  subnet_id       = each.value.subnet_id
  security_groups = each.value.security_groups
  private_ips     = each.value.private_ips
  description     = "${each.value.full_name}-${each.value.eni_name} ENI"
  tags            = merge(local.derived_tags[each.value.instance_name], each.value.tags, { Name = "${each.value.full_name}-${each.value.eni_name}" })
}

resource "aws_network_interface_attachment" "additional" {
  for_each = local.additional_enis_map

  instance_id          = aws_instance.this[each.value.instance_name].id
  network_interface_id = aws_network_interface.additional[each.key].id
  device_index         = each.value.device_index
}

#------------------------------------------------------------------------------
# EBS Volume Attachments
#------------------------------------------------------------------------------
locals {
  ebs_attachments = flatten([
    for instance_name, instance in local.instances : [
      for ebs_name, ebs in instance.ebs_block_devices : {
        key           = "${instance_name}-${ebs_name}"
        instance_name = instance_name
        device_name   = ebs.device_name
        ebs_id        = ebs.ebs_id
      }
    ]
  ])
  ebs_attachments_map = { for ebs in local.ebs_attachments : ebs.key => ebs }
}

resource "aws_volume_attachment" "this" {
  for_each = local.ebs_attachments_map

  device_name = each.value.device_name
  volume_id   = each.value.ebs_id
  instance_id = aws_instance.this[each.value.instance_name].id
}

#------------------------------------------------------------------------------
# Managed (new) EBS Volumes + Attachments
#------------------------------------------------------------------------------
locals {
  extra_ebs_volumes_flat = flatten([
    for instance_name, instance in local.instances : [
      for vol_name, vol in instance.extra_ebs_volumes : {
        key           = "${instance_name}-${vol_name}"
        vol_name      = vol_name
        instance_name = instance_name
        full_name     = instance.full_name
        device_name   = vol.device_name
        volume_size   = vol.volume_size
        volume_type   = try(vol.volume_type, "gp3")
        iops          = try(vol.iops, null)
        throughput    = try(vol.throughput, null)
        encrypted     = try(vol.encrypted, true)
        kms_key_id    = try(vol.kms_key_id, null)
        tags          = try(vol.tags, {})
        prevent_destroy = try(vol.prevent_destroy, false)
      }
    ]
  ])
  extra_ebs_volumes_map = { for v in local.extra_ebs_volumes_flat : v.key => v }
  extra_ebs_volumes_protected_map   = { for k, v in local.extra_ebs_volumes_map : k => v if v.prevent_destroy }
  extra_ebs_volumes_unprotected_map = { for k, v in local.extra_ebs_volumes_map : k => v if !v.prevent_destroy }
}

resource "aws_ebs_volume" "extra_unprotected" {
  for_each = local.extra_ebs_volumes_unprotected_map

  availability_zone = data.aws_subnet.selected[each.value.instance_name].availability_zone
  size              = each.value.volume_size
  type              = each.value.volume_type
  iops              = each.value.iops
  throughput        = each.value.throughput
  encrypted         = each.value.encrypted
  kms_key_id        = each.value.kms_key_id

  tags = merge(
    local.derived_tags[each.value.instance_name],
    local.instances[each.value.instance_name].tags,
    each.value.tags,
    { Name = "${each.value.full_name}-${each.value.vol_name}" },
  )
}

resource "aws_ebs_volume" "extra_protected" {
  for_each = local.extra_ebs_volumes_protected_map

  availability_zone = data.aws_subnet.selected[each.value.instance_name].availability_zone
  size              = each.value.volume_size
  type              = each.value.volume_type
  iops              = each.value.iops
  throughput        = each.value.throughput
  encrypted         = each.value.encrypted
  kms_key_id        = each.value.kms_key_id

  tags = merge(
    local.derived_tags[each.value.instance_name],
    local.instances[each.value.instance_name].tags,
    each.value.tags,
    { Name = "${each.value.full_name}-${each.value.vol_name}" },
  )

  lifecycle {
    prevent_destroy = true
  }
}

locals {
  extra_ebs_volume_ids = merge(
    { for k, v in aws_ebs_volume.extra_unprotected : k => v.id },
    { for k, v in aws_ebs_volume.extra_protected : k => v.id },
  )
}

resource "aws_volume_attachment" "extra" {
  for_each = local.extra_ebs_volumes_map

  device_name = each.value.device_name
  volume_id   = local.extra_ebs_volume_ids[each.key]
  instance_id = aws_instance.this[each.value.instance_name].id

  force_detach = true
}
