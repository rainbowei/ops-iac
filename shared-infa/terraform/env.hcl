locals {
  environment_tags = {
    environment = "prod"
  }

  # 供 root terragrunt.hcl 使用
  tf_modules_version = "v1.0.39"

  # 新增默认值，避免子模块访问缺失属性时报错
  # 子模块可以覆盖这些值（在更上层的 env.hcl 或对应环境文件中）
  service_template_version =  "v1.0.39"
  skip_outputs              = false
  external_ec2              = {}
  external_vpcs             = {}
  external_vpns             = {}
}