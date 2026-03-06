name_prefix = "projectname-environmentname-servicename"
site_a = {
  name_prefix    = "projectname-environmentname-servicename-singapore"
  database_name  = "global"
  engine         = "aurora-mysql"
  engine_version = "5.7.mysql_aurora.2.03.2"
  instance_class = "db.r6g.large"
  instances      = { for i in range(2) : i => { instance_class = "db.r5.large" } }
  kms_key_id     = "arn:aws:kms:us-east-1:123456789012:key/abcd1234-a123-456a-a12b-a123b4cd5678"

  create_db_subnet_group = true
  subnets                = ["subnet-1234", "subnet-5678"]

  skip_final_snapshot = true

}

site_b = {
  is_primary_cluster = false

  name_prefix    = "projectname-environmentname-servicename-jakarta"
  engine         = "aurora-mysql"
  engine_version = "5.7.mysql_aurora.2.03.2"
  source_region  = "ap-southeast-2"
  instance_class = "db.r6g.large"
  instances      = { for i in range(2) : i => { instance_class = "db.r5.large" } }
  kms_key_id     = aws_kms_key.secondary.arn

  vpc_id                 = "vpc-4567"
  create_db_subnet_group = true
  subnets                = ["subnet-1234", "subnet-5678"]
  allowed_cidr_blocks    = ["10.56.10.0/24", "10.56.11.0/24"]

  skip_final_snapshot = true

}
