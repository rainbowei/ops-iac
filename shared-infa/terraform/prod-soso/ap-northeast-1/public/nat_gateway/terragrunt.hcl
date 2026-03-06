include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/nat_gateway?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    public_subnets = {
      "public-alb" = ["subnet-mock-1a", "subnet-mock-1c", "subnet-mock-1d"]
    }
    private_route_table_ids = {
      "private-backend" = "rtb-mock-backend"
      "private-shared"  = "rtb-mock-shared"
      "private-bigdata" = "rtb-mock-bigdata"
    }
  }
}

inputs = {
  name_prefix = "${local.env}-soso"

  # 在公有子网创建 NAT Gateway
  subnet_id = dependency.network.outputs.public_subnets["public-alb"][0]

  # 私有子网路由表 (添加到 NAT Gateway 的默认路由)
  private_route_table_ids = [
    dependency.network.outputs.private_route_table_ids["private-backend"],
    dependency.network.outputs.private_route_table_ids["private-shared"],
    dependency.network.outputs.private_route_table_ids["private-bigdata"],
    # EKS 节点/Pod 子网也需要出网能力（拉镜像、访问 STS/ECR 等），否则 NodeGroup 会卡在 creating 并报实例无法加入集群
    dependency.network.outputs.private_route_table_ids["private-eks-node01"],
    dependency.network.outputs.private_route_table_ids["private-eks-node02"],
    dependency.network.outputs.private_route_table_ids["private-eks-pod01"],
    dependency.network.outputs.private_route_table_ids["private-eks-pod02"],
  ]

  tags = {
    Name    = "${local.env}-soso-nat-gateway"
    Service = "nat-gateway"
    Layer   = "network"
  }
}

