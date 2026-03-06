data "aws_caller_identity" "current" {}

# CloudWatch Log Group for MSK broker logs
resource "aws_cloudwatch_log_group" "msk" {
  count = var.cloudwatch_logs_enabled && var.cloudwatch_log_group == "" ? 1 : 0

  name              = "/aws/msk/${var.name_prefix}"
  retention_in_days = 30

  tags = merge(
    var.tags,
    { "Name" : "${var.name_prefix}-log-group" }
  )
}

# MSK Configuration
resource "aws_msk_configuration" "this" {
  name              = "${var.name_prefix}-configuration"
  kafka_versions    = [var.kafka_version]
  description       = "MSK configuration for ${var.name_prefix}"

  server_properties = <<PROPERTIES
auto.create.topics.enable=${var.auto_create_topics_enable}
default.replication.factor=${var.default_replication_factor}
min.insync.replicas=${var.min_insync_replicas}
num.io.threads=8
num.network.threads=5
num.partitions=${var.num_partitions}
num.replica.fetchers=2
replica.lag.time.max.ms=30000
socket.receive.buffer.bytes=102400
socket.request.max.bytes=104857600
socket.send.buffer.bytes=102400
unclean.leader.election.enable=true
zookeeper.session.timeout.ms=18000
log.retention.hours=${var.log_retention_hours}
PROPERTIES
}

# MSK Cluster
resource "aws_msk_cluster" "this" {
  cluster_name           = var.name_prefix
  kafka_version          = var.kafka_version
  number_of_broker_nodes = var.number_of_broker_nodes

  broker_node_group_info {
    instance_type   = var.broker_instance_type
    client_subnets  = var.subnet_ids
    security_groups = var.security_group_ids

    storage_info {
      ebs_storage_info {
        volume_size = var.ebs_volume_size
      }
    }
  }

  configuration_info {
    arn      = aws_msk_configuration.this.arn
    revision = aws_msk_configuration.this.latest_revision
  }

  encryption_info {
    encryption_at_rest_kms_key_arn = var.encryption_at_rest_kms_key_arn

    encryption_in_transit {
      client_broker = var.client_broker_encryption
      in_cluster    = true
    }
  }

  enhanced_monitoring = var.enhanced_monitoring

  logging_info {
    broker_logs {
      cloudwatch_logs {
        enabled   = var.cloudwatch_logs_enabled
        log_group = var.cloudwatch_logs_enabled ? (var.cloudwatch_log_group != "" ? var.cloudwatch_log_group : aws_cloudwatch_log_group.msk[0].name) : null
      }

      s3 {
        enabled = var.s3_logs_enabled
        bucket  = var.s3_logs_enabled ? var.s3_logs_bucket : null
        prefix  = var.s3_logs_enabled ? var.s3_logs_prefix : null
      }
    }
  }

  tags = merge(
    var.tags,
    { "Name" : "${var.name_prefix}-cluster" }
  )
}

