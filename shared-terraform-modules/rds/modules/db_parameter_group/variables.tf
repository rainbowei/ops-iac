variable "create" {
  description = "Whether to create this resource or not?"
  type        = bool
  default     = true
}

variable "name" {
  description = "The name of the DB parameter group"
  type        = string
  default     = ""
}

variable "description" {
  description = "The description of the DB parameter group"
  type        = string
  default     = ""
}

variable "family" {
  description = "The child-level family of the DB parameter group"
  type        = string
  default     = null
}

variable "parameters" {
  description = "A list of DB parameter maps to apply"
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string)
  }))
  default = []
}

variable "tags" {
  description = "A mapping of tags to assign to the resource"
  type        = map(string)
  default     = {}
}

variable "mysql_osl_standard_parameters" {
  description = "A list of DB parameter maps to apply for MySQL instances"
  type = list(object({
    name         = string
    value        = string
    apply_method = string
  }))
  default = [
    {
      # The default value for max_connections can sometimes be too low for applications with connection pool configurations allowing a large number of connections or for shared DB instances.
      name         = "max_connections"
      value        = "1000"
      apply_method = "pending-reboot"
    },
    {
      # See failed login attempts for issue diagnosis.
      name         = "log_error_verbosity"
      value        = "2"
      apply_method = "immediate"
    },
    {
      # Increasing the redolog size from the default of 128MB to 600M for performance with an increase on crash recovery times as a result.
      name         = "innodb_log_file_size"
      value        = "629145600"
      apply_method = "pending-reboot"
    },
    {
      # Changed from the default value of all because this feature was useful hitorically when using slow disks but can cause very long shutdown times during upgrades so should be avoided
      name         = "innodb_change_buffering"
      value        = "none"
      apply_method = "immediate"
    },
    {
      # Effects the I/O assigned to background tasks, the default is 200
      name         = "innodb_io_capacity"
      value        = "1000"
      apply_method = "immediate"
    },
    {
      # To stop long running queries so readily writing internal temporary tables to disk and effecting perforance, step 1
      name         = "tmp_table_size"
      value        = "67108864"
      apply_method = "immediate"
    },
    {
      # To stop long running queries so readily writing internal temporary tables to disk and effecting perforance, step 2
      name         = "max_heap_table_size"
      value        = "67108864"
      apply_method = "immediate"
    },
    {
      # Enable the innodb lock monitor for fault diagnosis even when there are no current conflicts for a locked object
      name         = "innodb_status_output_locks"
      value        = "1"
      apply_method = "immediate"
    },
    {
      # Allows the better reuse of connection handling threads and upped from the default of 14
      name         = "thread_cache_size"
      value        = "18"
      apply_method = "immediate"
    },
    {
      # Set to 64m
      name         = "max_allowed_packet"
      value        = "67108864"
      apply_method = "immediate"
    },
  ]
}

variable "postgres_osl_standard_parameters" {
  description = "A list of tuned/optimal DB parameter maps to apply for PostgreSQL instances"
  type = list(object({
    name         = string
    value        = string
    apply_method = string
  }))
  default = [
    {
      # The value in KB for memory assigned to operations like index builds and vacuum processes, the default of 64MB is not usually enough so we set to 256MB
      name         = "maintenance_work_mem"
      value        = "262144"
      apply_method = "immediate"
    },
    {
      # To reduce the number of writes to the wal log and checkpoint frequency to improve write performance. A higher value increases the time needed for crash recovery. Specified in MB default 1024 we set to 4G
      name         = "max_wal_size"
      value        = "4096"
      apply_method = "immediate"
    },
    {
      # To reduce the number of writes to the wal log and checkpoint frequency to improve write performance especially for sudden bursts of write activity during batch jobs. Specified in MB default 80 we set to 512
      name         = "min_wal_size"
      value        = "512"
      apply_method = "immediate"
    },
    {
      # To reduce the frequency of checkpoints we change to 10min from the default of 5mins which is generally considered to be too conservative. The values are in seconds.
      name         = "checkpoint_timeout"
      value        = "600"
      apply_method = "immediate"
    },
    {
      # Effects whether to vacuum a table based on the changes the default of 0.2 / 20% is not always enough on larger databases with a lot of UPDATE and DELETE activity.
      name         = "autovacuum_vacuum_scale_factor"
      value        = "0.1"
      apply_method = "immediate"
    },
    {
      # To reduce the throttling of the vacuum process we increase the tokens per run from the default of 200 to 1000 to ensure that the vacuum process can keep pace with the number of dead tuples.
      name         = "autovacuum_vacuum_cost_limit"
      value        = "1000"
      apply_method = "immediate"
    },
    {
      # The default value for max_connections can sometimes be too low for applications with connection pool configurations allowing a large number of connections or for shared DB instances.
      name         = "max_connections"
      value        = "1000"
      apply_method = "pending-reboot"
    }
  ]
}

variable "mysql_aurora_osl_standard_parameters" {
  description = "A list of DB parameter maps to apply for MySQL instances"
  type = list(object({
    name         = string
    value        = string
    apply_method = string
  }))
  default = [
    {
      # The default value for max_connections can sometimes be too low for applications with connection pool configurations allowing a large number of connections or for shared DB instances.
      name         = "max_connections"
      value        = "1000"
      apply_method = "pending-reboot"
    },
    {
      # See failed login attempts for issue diagnosis.
      name         = "log_error_verbosity"
      value        = "2"
      apply_method = "immediate"
    },
    {
      # To stop long running queries so readily writing internal temporary tables to disk and effecting perforance, step 1
      name         = "tmp_table_size"
      value        = "67108864"
      apply_method = "immediate"
    },
    {
      # To stop long running queries so readily writing internal temporary tables to disk and effecting perforance, step 2
      name         = "max_heap_table_size"
      value        = "67108864"
      apply_method = "immediate"
    },
    {
      # Enable the innodb lock monitor for fault diagnosis even when there are no current conflicts for a locked object
      name         = "innodb_status_output_locks"
      value        = "1"
      apply_method = "immediate"
    },
    {
      # Allows the better reuse of connection handling threads and upped from the default of 14
      name         = "thread_cache_size"
      value        = "18"
      apply_method = "immediate"
    },
    {
      # Setting to 64M
      name         = "max_allowed_packet"
      value        = "67108864"
      apply_method = "immediate"
    },
    {
      # Enabling the performance schema for extra perf analysis and so the perf insights can show wait events - 1
      name         = "performance_schema"
      value        = "1"
      apply_method = "pending-reboot"
    },
    {
      # Enabling the performance schema for extra perf analysis and so the perf insights can show wait events - 2
      name         = "performance-schema-consumer-events-waits-current"
      value        = "ON"
      apply_method = "pending-reboot"
    },
    {
      # Enabling the performance schema for extra perf analysis and so the perf insights can show wait events - 3
      name         = "performance-schema-instrument"
      value        = "wait/%=ON"
      apply_method = "pending-reboot"
    },
  ]
}

variable "postgres_aurora_osl_standard_parameters" {
  description = "A list of tuned/optimal DB parameter maps to apply for PostgreSQL instances"
  type = list(object({
    name         = string
    value        = string
    apply_method = string
  }))
  default = [
    {
      # The value in KB for memory assigned to operations like index builds and vacuum processes, the default of 64MB is not usually enough so we set to 256MB
      name         = "maintenance_work_mem"
      value        = "262144"
      apply_method = "immediate"
    },
    {
      # The default value for max_connections can sometimes be too low for applications with connection pool configurations allowing a large number of connections or for shared DB instances.
      name         = "max_connections"
      value        = "1000"
      apply_method = "pending-reboot"
    }
  ]
}

variable "sqlserver_osl_standard_parameters" {
  description = "A list of tuned/optimal OSL standard DB parameter maps to apply for SQL Server instances"
  type = list(object({
    name         = string
    value        = string
    apply_method = string
  }))
  default = [
    {
      # Set as the default of 0 can use all vCPUs and lead to a runaway query causing system-wide impact, for larger instances running analytical workloads this can be upped to the number of vCPUs but never more.
      name         = "max degree of parallelism"
      value        = "4"
      apply_method = "immediate"
    },
    {
      # The default of 5 for this setting favours running queries in parallel too readily and was more applicable back when compute resources were slower and so worth the coordination overhead.
      name         = "cost threshold for parallelism"
      value        = "50"
      apply_method = "immediate"
    },
    {
      #  As the name suggests not suitable for analtical workloads, works by only saving a SQL execution plan stub thus saving space in the plan cache.
      name         = "optimize for ad hoc workloads"
      value        = "1"
      apply_method = "immediate"
    }
  ]
}

variable "oracle_osl_standard_parameters" {
  description = "A list of tuned/optimal OSL Standard DB parameter maps to apply for Oracle instances"
  type = list(object({
    name         = string
    value        = string
    apply_method = string
  }))
  default = [
    {
      # The default value for sessions can often be too low for applications with connection pool configurations allowing a large number of connections or for shared DB instances.
      name         = "sessions"
      value        = "1000"
      apply_method = "pending-reboot"
    },
    {
      # Set undo_retnetion to 12hrs so that very long running queries do not encounter snapshot too old errors
      name         = "undo_retention"
      value        = "43200"
      apply_method = "immediate"
    },
    {
      # To allow larger packet TCP packet sizes esp useful with latency sensitive applications talking to Oracle to be used this setting must be matched on the client side sqlnet.ora
      name         = "sqlnetora.default_sdu_size"
      value        = "65534"
      apply_method = "immediate"
    },
    {
      # Increasing the received packet buffer as we allow larger TCP packets
      name         = "sqlnetora.recv_buf_size"
      value        = "65534"
      apply_method = "immediate"
    },
    {
      # Increasing the send packet buffer as we allow larger TCP packets
      name         = "sqlnetora.send_buf_size"
      value        = "65534"
      apply_method = "immediate"
    }
  ]
}
