variable "vpc_id" {
  default = "vpc-00000000000000000"
}

variable "subnet_names" {
  default = [
    "example-private-subnet-1a",
    "example-private-subnet-1b",
  ]
}
