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
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/eks?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-eks-node01" = ["subnet-node01-1a", "subnet-node01-1c", "subnet-node01-1d"]
      "private-eks-pod01"  = ["subnet-pod01-1a", "subnet-pod01-1c", "subnet-pod01-1d"]
    }
  }
}

inputs = {
  cluster_name    = "${local.env}-soso-eks01"
  cluster_version = "1.34"

  vpc_id = dependency.network.outputs.vpc_id

  # Node 节点使用 private-eks-node01 子网
  node_subnet_ids = dependency.network.outputs.private_subnets["private-eks-node01"]

  # Pod 使用 private-eks-pod01 子网 (VPC CNI 自定义网络)
  pod_subnet_ids           = dependency.network.outputs.private_subnets["private-eks-pod01"]
  enable_custom_networking = true

  # Control Plane ENI 使用 Node 子网
  control_plane_subnet_ids = dependency.network.outputs.private_subnets["private-eks-node01"]

  # API 访问配置
  cluster_endpoint_private_access = true
  cluster_endpoint_public_access  = false

  # 启用 IRSA
  enable_irsa = true

  # 集群日志
  cluster_enabled_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  # 托管节点组配置
  node_groups = {
    "general" = {
      # 临时改为 T 系列（与 m6i.xlarge 同等 4C/16G），并避免多机型触发 EC2 Fleet
      instance_types = ["t3.xlarge"]
      capacity_type  = "ON_DEMAND"
      disk_size      = 100
      min_size       = 2
      max_size       = 10
      desired_size   = 3
      labels = {
        "node-type" = "general"
      }
      tags = {
        NodeGroup = "general"
      }
    }
  }

  # 集群插件
  cluster_addons = {
    coredns = {
      resolve_conflicts = "OVERWRITE"
    }
    kube-proxy = {
      resolve_conflicts = "OVERWRITE"
    }
    vpc-cni = {
      resolve_conflicts = "OVERWRITE"
      # VPC CNI 配置：启用自定义网络
      configuration_values = jsonencode({
        env = {
          AWS_VPC_K8S_CNI_CUSTOM_NETWORK_CFG = "true"
          ENI_CONFIG_LABEL_DEF               = "topology.kubernetes.io/zone"
        }
      })
    }
    aws-ebs-csi-driver = {
      resolve_conflicts = "OVERWRITE"
    }
  }

  tags = {
    Cluster     = "${local.env}-soso-eks01"
    ManagedBy   = "Terraform"
  }
}

