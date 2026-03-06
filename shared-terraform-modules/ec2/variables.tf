#------------------------------------------------------------------------------
# Instances Map (for multiple instances)
#------------------------------------------------------------------------------
variable "instances" {
  description = "Map of EC2 instances to create. Key is the instance name."
  type = map(object({
    ami                          = string
    instance_type                = optional(string, "t3.micro")
    availability_zone            = optional(string)
    subnet_id                    = string
    vpc_security_group_ids       = optional(list(string))
    private_ip                   = optional(string)
    secondary_private_ips        = optional(list(string), [])
    key_name                     = optional(string)
    iam_instance_profile         = optional(string)
    user_data                    = optional(string)
    user_data_base64             = optional(string)
    monitoring                   = optional(bool, true)
    ebs_optimized                = optional(bool)
    disable_api_termination      = optional(bool)
    hibernation                  = optional(bool)
    associate_public_ip_address  = optional(bool)
    cpu_core_count               = optional(number)
    cpu_threads_per_core         = optional(number)
    cpu_credits                  = optional(string)
    root_block_device            = optional(list(any), [])
    ebs_block_devices            = optional(map(object({
      device_name = string
      ebs_id      = string
    })), {})
    # Create and attach new EBS volumes (data disks) managed by this module.
    # Note: On Nitro instances, the attached device name may appear as /dev/nvme*.
    extra_ebs_volumes = optional(map(object({
      device_name   = string               # e.g. /dev/sdf
      volume_size   = number               # GiB
      volume_type   = optional(string, "gp3")
      iops          = optional(number)
      throughput    = optional(number)
      encrypted     = optional(bool, true)
      kms_key_id    = optional(string)
      tags          = optional(map(string), {})
      prevent_destroy = optional(bool, false)
    })), {})
    additional_network_interface = optional(map(object({
      device_index    = number
      subnet_id       = string
      private_ips     = optional(list(string))
      security_groups = list(string)
    })), {})
    tags = optional(map(string), {})
  }))
  default = {}
}

#------------------------------------------------------------------------------
# Common Settings (applied to all instances if not overridden)
#------------------------------------------------------------------------------
variable "common_ami" {
  description = "Default AMI ID for all instances (can be overridden per instance)"
  type        = string
  default     = null
}

variable "common_instance_type" {
  description = "Default instance type (can be overridden per instance)"
  type        = string
  default     = "t3.micro"
}

variable "common_vpc_security_group_ids" {
  description = "Default security group IDs (can be overridden per instance)"
  type        = list(string)
  default     = []
}

variable "common_key_name" {
  description = "Default key name (can be overridden per instance)"
  type        = string
  default     = null
}

variable "common_iam_instance_profile" {
  description = "Default IAM instance profile (can be overridden per instance)"
  type        = string
  default     = null
}

variable "common_user_data" {
  description = "Default user_data for all instances (can be overridden per instance with instances[*].user_data)"
  type        = string
  default     = null
}

variable "common_user_data_base64" {
  description = "Default user_data_base64 for all instances (can be overridden per instance with instances[*].user_data_base64)"
  type        = string
  default     = null
}

variable "common_tags" {
  description = "Common tags applied to all instances"
  type        = map(string)
  default     = {}
}

#------------------------------------------------------------------------------
# Other Settings
#------------------------------------------------------------------------------
variable "name_prefix" {
  description = "Prefix for instance names"
  type        = string
  default     = ""
}

variable "user_data_replace_on_change" {
  description = "When used in combination with user_data will trigger a destroy and recreate when set to true"
  type        = bool
  default     = true
}

variable "enable_volume_tags" {
  description = "Whether to enable volume tags"
  type        = bool
  default     = true
}

variable "metadata_http_put_response_hop_limit" {
  description = "Desired HTTP PUT response hop limit for instance metadata requests"
  type        = number
  default     = 1
}
