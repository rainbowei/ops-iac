include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region
  aws_account_id = local.account_vars.locals.aws_account_id
}

terraform {
  # Use local path to avoid missing module in older tf_modules_version tags
  source = "${get_repo_root()}/shared-terraform-modules/iam_instance_profile"
}

inputs = {
  name_prefix           = "${local.env}-ops-jenkins"
  role_name             = "${local.env}-ops-jenkins-role"
  instance_profile_name = "${local.env}-ops-jenkins-profile"
  policy_name           = "${local.env}-ops-jenkins-s3-read-policy"

  # Allow Jenkins EC2 to pull images from ECR without static credentials
  managed_policy_arns = [
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
  ]

  # Read-only access for Jenkins bootstrap restore:
  # - s3://soso-iac/jenkins/plugins.tar.gz
  # - s3://soso-iac/jenkins/jobs.tar.gz (or job.tar.gz)
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowListBucketForJenkinsPrefix"
        Effect = "Allow"
        Action = [
          "s3:ListBucket",
          "s3:GetBucketLocation",
        ]
        Resource = "arn:aws:s3:::soso-iac"
        Condition = {
          StringLike = {
            "s3:prefix" = [
              "jenkins/*",
            ]
          }
        }
      },
      {
        Sid    = "AllowGetObjectsUnderJenkinsPrefix"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
        ]
        Resource = "arn:aws:s3:::soso-iac/jenkins/*"
      },
      {
        Sid    = "AllowDescribeForBootstrap"
        Effect = "Allow"
        Action = [
          "sts:GetCallerIdentity",
          "ec2:DescribeVolumes",
        ]
        Resource = "*"
      },
      # Allow pushing images to a specific ECR repository (base/eclipse-temurin)
      {
        Sid    = "AllowECRAuthToken"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
        ]
        Resource = "*"
      },
      # Allow Jenkins to auto-create ECR repositories on demand (before docker push)
      # Note: CreateRepository does not support resource-level permissions; must be "*".
      {
        Sid    = "AllowECRCreateRepository"
        Effect = "Allow"
        Action = [
          "ecr:CreateRepository",
          "ecr:TagResource",
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowECRPushAllRepositories"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:DescribeRepositories",
          "ecr:DescribeImages"
        ]
        Resource = "arn:aws:ecr:${local.aws_region}:${local.aws_account_id}:repository/*"
      }
    ]
  })

  tags = merge(
    local.environment_vars.locals.environment_tags,
    local.account_vars.locals.common_tags,
    {
      Service = "jenkins"
      Layer   = "devops"
      Name    = "${local.env}-ops-jenkins-profile"
    }
  )
}

