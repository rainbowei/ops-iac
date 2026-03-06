variable "bucket_name" {
  description = "S3 bucket name (must be globally unique)"
  type        = string
}

variable "tags" {
  description = "Tags to apply to the bucket"
  type        = map(string)
  default     = {}
}

