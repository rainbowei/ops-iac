variable "create" {
  description = "Whether to create this resource or not?"
  type        = bool
  default     = true
}

variable "name" {
  description = "The name of the option group"
  type        = string
  default     = ""
}

variable "option_group_description" {
  description = "The description of the option group"
  type        = string
  default     = ""
}

variable "engine_name" {
  description = "Specifies the name of the engine that this option group should be associated with"
  type        = string
  default     = null
}

variable "major_engine_version" {
  description = "Specifies the major version of the engine that this option group should be associated with"
  type        = string
  default     = null
}

variable "options" {
  description = "A list of Options to apply"
  type        = any
  default     = []
}

variable "mysql_osl_standard_options" {
  description = "A list of DB options to apply for MySQL instances"
  type        = any
  default = [
    {
      # For auditing of connection attempts.
      option_name = "MARIADB_AUDIT_PLUGIN"

      option_settings = [
        {
          name  = "SERVER_AUDIT_EVENTS"
          value = "CONNECT,QUERY_DDL"
        },
        {
          name  = "SERVER_AUDIT_FILE_ROTATIONS"
          value = "35"
        }
      ]
    },
  ]
}

variable "sqlserver_osl_standard_options" {
  description = "A list of DB options to apply for SQLServer instances"
  type        = any
  default     = []
}

variable "oracle_osl_standard_options" {
  description = "A list of DB options to apply for Oracle instances"
  type        = any
  default = [
    {
      # For running statspack perf reports.
      option_name = "STATSPACK"
    },
    {
      # For running doing datapump exports to S3 needs associated IAM role.
      option_name = "S3_INTEGRATION"
    }
  ]
}


variable "timeouts" {
  description = "Define maximum timeout for deletion of `aws_db_option_group` resource"
  type        = map(string)
  default = {
    delete = "15m"
  }
}

variable "tags" {
  description = "A mapping of tags to assign to the resource"
  type        = map(string)
  default     = {}
}
