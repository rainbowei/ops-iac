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

variable "cluster_parameters" {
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
      # Set a unicode characterset for new databases created to handle characters from multiple languages.
      name         = "character_set_server"
      value        = "utf8mb4"
      apply_method = "immediate"
    },
    {
      # Ensure the client uses the same characterset as above
      name         = "character_set_client"
      value        = "utf8mb4"
      apply_method = "immediate"
    },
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
      # Set to 64m
      name         = "max_allowed_packet"
      value        = "67108864"
      apply_method = "immediate"
    },
    {
      # Allowing scheduled events to be created at the DB level
      name         = "event_scheduler"
      value        = "ON"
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
