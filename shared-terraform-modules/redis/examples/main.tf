provider "aws" {
  region = "ap-southeast-1"
}

resource "random_id" "id" {
  byte_length = 4
}

module "redis" {
  source             = "../"
  name_prefix        = "redis-example-${random_id.id.hex}"
  kms_key_id         = "arn:aws:kms:ap-southeast-1:977807541405:alias/test"
  subnet_ids         = data.aws_subnets.subnets.ids
  security_group_ids = ["sg-000000000000"]
}

output "redis" {
  value = module.redis
}
