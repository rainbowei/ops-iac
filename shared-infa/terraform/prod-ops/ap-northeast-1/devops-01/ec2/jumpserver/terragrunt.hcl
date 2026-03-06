include "root" {
  path = find_in_parent_folders()
}

locals {
  account_vars     = read_terragrunt_config(find_in_parent_folders("account.hcl"))
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  region_vars      = read_terragrunt_config(find_in_parent_folders("region.hcl"))

  env        = local.environment_vars.locals.environment_tags.environment
  aws_region = local.region_vars.locals.aws_region
  azs        = ["ap-northeast-1a", "ap-northeast-1c", "ap-northeast-1d"]

  # EC2 模块要求 instances[*].ami 必填（当前模块版本如此），这里用同一个值复用
  instance_ami = "ami-0aec5ae807cea9ce0" # Ubuntu Server 24.04 LTS (ap-northeast-1)
}

terraform {
  source = "git@github.com:sosovalue-tech/ops-iac.git//shared-terraform-modules/ec2?ref=${local.environment_vars.locals.tf_modules_version}"
}

dependency "network" {
  config_path  = "../../../network/vpc"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    vpc_id = "vpc-MOCK"
    private_subnets = {
      "private-devops01" = [
        "subnet-00000000000000000",
        "subnet-00000000000000001",
        "subnet-00000000000000002",
      ]
    }
  }
}

dependency "security_groups" {
  config_path  = "../../../security_groups"
  skip_outputs = lookup(local.environment_vars.locals, "skip_outputs", false)

  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan", "state", "destroy", "show"]
  mock_outputs = {
    security_groups = {
      jumpserver = { id = "sg-mock" }
    }
  }
}

inputs = {
  name_prefix = "${local.env}-ops"

  common_ami                    = local.instance_ami
  common_instance_type          = "t3.large"  # Jumpserver 建议至少 4GB 内存
  common_key_name               = "terraform-test"
  common_vpc_security_group_ids = [dependency.security_groups.outputs.security_groups.jumpserver.id]

  common_tags = {
    Service = "jumpserver"
    Layer   = "devops"
  }

  # Jumpserver 安装脚本 (Ubuntu 24.04 - Docker Compose 方式)
  common_user_data = <<-EOF
    #!/bin/bash
    set -e
    
    # 更新系统
    apt-get update -y
    apt-get upgrade -y
    
    # 安装必要依赖
    apt-get install -y curl wget git vim net-tools
    
    # 安装 Docker
    apt-get install -y docker.io docker-compose-v2
    systemctl enable docker
    systemctl start docker
    
    # 创建 Jumpserver 安装目录
    mkdir -p /opt/jumpserver
    cd /opt/jumpserver
    
    # 下载 Jumpserver 安装脚本
    curl -sSL https://resource.fit2cloud.com/jumpserver/jumpserver/releases/latest/download/quick_start.sh -o quick_start.sh
    chmod +x quick_start.sh
    
    # 生成随机密钥
    SECRET_KEY=$(cat /dev/urandom | tr -dc 'a-zA-Z0-9' | head -c 50)
    BOOTSTRAP_TOKEN=$(cat /dev/urandom | tr -dc 'a-zA-Z0-9' | head -c 24)
    
    # 创建配置文件
    cat > /opt/jumpserver/.env <<ENVFILE
    # Jumpserver 配置
    SECRET_KEY=$${SECRET_KEY}
    BOOTSTRAP_TOKEN=$${BOOTSTRAP_TOKEN}
    
    # 数据库配置 (使用内置数据库)
    DB_ENGINE=mysql
    DB_HOST=mysql
    DB_PORT=3306
    DB_USER=jumpserver
    DB_PASSWORD=JumpServer@2024
    DB_NAME=jumpserver
    
    # Redis 配置 (使用内置 Redis)
    REDIS_HOST=redis
    REDIS_PORT=6379
    REDIS_PASSWORD=JumpServer@2024
    
    # 访问配置
    HTTP_PORT=80
    HTTPS_PORT=443
    SSH_PORT=2222
    ENVFILE
    
    # 使用一键安装脚本
    echo "y" | ./quick_start.sh

    # 固定 admin 初始密码（避免不同版本随机生成导致无法登录）
    # ⚠️ 安全提示：这是明文写入 user-data，会出现在 /var/log/cloud-init-output.log
    # 建议首次登录后立刻修改密码，或把该值改成你自己的强密码。
    JMS_ADMIN_PASSWORD='S)gzv=K}6R&MZYuGyj9NS0s'

    echo "=========================================="
    echo "准备设置 Jumpserver 初始管理员密码..."
    echo "admin 初始密码将被设置为: $${JMS_ADMIN_PASSWORD}"
    echo "=========================================="

    # ⚠️ 注意：quick_start.sh 会创建 installer 目录，例如 /opt/jumpserver-installer-v4.10.15
    # docker compose 文件通常在 installer 目录里，而不是 /opt/jumpserver
    INSTALLER_DIR=$(ls -d /opt/jumpserver-installer-v* 2>/dev/null | sort -V | tail -n 1 || true)
    if [[ -z "$${INSTALLER_DIR}" ]]; then
      echo "ERROR: cannot find /opt/jumpserver-installer-v* directory"
      exit 1
    fi

    echo "Using installer dir: $${INSTALLER_DIR}"
    cd "$${INSTALLER_DIR}"

    # 等待 jms_core 容器就绪（避免过早 exec 失败）
    # 只判断容器名是否存在/可见，避免 grep -E 的 \\s 兼容性问题
    for i in $(seq 1 90); do
      if docker ps --format '{{.Names}}' | grep -qx 'jms_core'; then
        break
      fi
      sleep 5
    done

    if ! docker ps --format '{{.Names}}' | grep -qx 'jms_core'; then
      echo "ERROR: jms_core not running"
      docker ps || true
      exit 1
    fi

    # 在 jms_core 容器内执行 Django shell 重置 admin 密码（用环境变量传入，避免特殊字符转义问题）
    docker exec -i -e JMS_ADMIN_PASSWORD="$${JMS_ADMIN_PASSWORD}" jms_core bash -lc '
      set -euo pipefail
      MP=""
      [ -f /opt/jumpserver/apps/manage.py ] && MP=/opt/jumpserver/apps/manage.py
      [ -z "$MP" ] && [ -f /opt/jumpserver/manage.py ] && MP=/opt/jumpserver/manage.py
      [ -z "$MP" ] && MP=$(find / -maxdepth 4 -name manage.py 2>/dev/null | head -n 1)
      echo "manage.py=$MP"
      PY="/opt/py3/bin/python"
      if [ ! -x "$PY" ]; then
        PY="$(command -v python3 || command -v python)"
      fi
      echo "python=$PY"
      "$PY" "$MP" shell -c "import os; from users.models import User; pwd=os.environ[\"JMS_ADMIN_PASSWORD\"]; u=User.objects.get(username=\"admin\"); u.set_password(pwd); u.save(); print(\"admin password reset ok\")"
    '
    
    # 输出访问信息
    echo "=========================================="
    echo "Jumpserver 安装完成!"
    echo "访问地址: http://<服务器IP>"
    echo "默认用户: admin"
    echo "默认密码: $${JMS_ADMIN_PASSWORD}"
    echo "=========================================="
  EOF

  instances = {
    "jumpserver01" = {
      ami               = local.instance_ami
      instance_type     = "t3.large"
      availability_zone = local.azs[0]
      subnet_id         = dependency.network.outputs.private_subnets["private-devops01"][0]
      tags = {
        Name = "${local.env}-ops-jumpserver01"
      }
    }
  }
}

