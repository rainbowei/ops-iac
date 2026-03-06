name_prefix           = "test"
subnet_ids            = ["subnet-0000", "subnet-00000"]
kms_key_id            = "arn:aws:kms:ap-southeast-1:977807541405:alias/test"
security_group_ids    = ["sg-000000000000"]
number_cache_clusters = 4
parameters = [
  {
    name  = "cluster-enabled"
    value = "yes"
  }
]
