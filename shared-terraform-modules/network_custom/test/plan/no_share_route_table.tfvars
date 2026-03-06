name_prefix = "nonprod-sre"

vpc_cidr_block = "10.0.0.0/16"

use_shared_route_table = false

availability_zones = {
  "ap-southeast-1a" = {
    subnets = {
      "lb" = {
        cidr = "10.0.1.0/24"
        routes = [
          {
            cidr_block = "0.0.0.0/0"
            gateway_id = "igw-123456"
          }
        ]
      }
      "public" = {
        is_public = true
        cidr      = "10.0.1.0/24"
        routes = [
          {
            cidr_block = "0.0.0.0/0"
            gateway_id = "igw-123456"
          }
        ]
      }
    }
  },
  "ap-southeast-1b" = {
    subnets = {
      "lb" = {
        cidr = "10.0.2.0/24"
        routes = [
          {
            cidr_block = "0.0.0.0/0"
            gateway_id = "igw-123456"
          }
        ]
      }
      "public" = {
        is_public = true
        cidr      = "10.0.1.0/24"
        routes = [
          {
            cidr_block = "0.0.0.0/0"
            gateway_id = "igw-123456"
          }
        ]
      }
      "db" = {
        cidr = "10.0.2.0/24"
        routes = [
          {
            cidr_block = "0.0.0.0/0"
            gateway_id = "igw-123456"
          }
        ]
      }
    }
  }
}
