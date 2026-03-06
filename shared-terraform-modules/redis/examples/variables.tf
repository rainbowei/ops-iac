variable "vpc_name" {
  type    = string
  default = "staging-data"
}

variable "subnet_names" {
  type = list(string)
  default = [
    "oat-data reporting Subnet 1a 10.60.111.0/24",
    "oat-data reporting Subnet 1b 10.60.112.0/24",
    "oat-data reporting Subnet 1c 10.60.113.0/24",
  ]
}
