name              = "test"
availability_zone = "ap-southeast-1a"
ami               = "ami-0abb8f6b71e7614d5"
subnet_id         = "subnet-0b8253c19a52fd196"
security_groups   = "sg-0734b7bce681c42c4"
additional_network_interface = {
  "second" = {
    device_index    = 1
    subnet_id       = "subnet-083860a3e41269188"
    security_groups = ["sg-0734b7bce681c42c4"]
  }
  "second" = {
    device_index    = 2
    subnet_id       = "subnet-083860a3e41269188"
    security_groups = ["sg-0734b7bce681c42c4"]
    private_ips     = ["192.168.0.2", "192.168.0.3"]
  }
}
