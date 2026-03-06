module "network" {
  source = "../"

  name_prefix = "test"

  vpc_cidr_block = "10.0.0.0/16"

  use_shared_route_table = true

  availability_zones = {
    "ap-southeast-1a" = {
      subnets = {
        "lb" = {
          cidr = "10.11.1.0/24"
          routes = [
            {
              cidr_block = "0.0.0.0/0"
              gateway_id = "igw-123456"
            }
          ]
        }
        "public" = {
          is_public = true
          cidr      = "10.22.1.0/24"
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
          cidr = "10.11.2.0/24"
          routes = [
            {
              cidr_block = "0.0.0.0/0"
              gateway_id = "igw-123456"
            }
          ]
        }
        "public" = {
          is_public = true
          cidr      = "10.22.2.0/24"
          routes = [
            {
              cidr_block = "0.0.0.0/0"
              gateway_id = "igw-123456"
            }
          ]
        }
        "db" = {
          cidr = "10.11.2.0/24"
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
}
