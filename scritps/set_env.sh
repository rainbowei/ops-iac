#!/usr/bin/env bash
# 用法（必须 source 才会把环境变量写入“当前 shell”）：
#   source /Users/samson/Desktop/ops-iac/scritps/set_env.sh
# 或：
#   . /Users/samson/Desktop/ops-iac/scritps/set_env.sh

export AWS_REGIONS="ap-northeast-1"
export JUMPSERVER_URL="http://jumpserver.ops.internal"
export JUMPSERVER_ACCESS_KEY="d3c4d80c-036c-4442-9c2f-d0042815b8ea"
export JUMPSERVER_SECRET_KEY="v5sTElA0V5gdAJP1ZGWodpyjxM2oPiiAMBqx"
export JUMPSERVER_TOKEN="v5sTElA0V5gdAJP1ZGWodpyjxM2oPiiAMBqx"

# 同步后自动绑定 SSH 用户（ubuntu + 私钥）
export JUMPSERVER_SSH_USERNAME="ubuntu"
export JUMPSERVER_SSH_PRIVATE_KEY_FILE="/root/pem/terraform-test.pem"

# 如果你用 Token/Bearer 认证再打开这一行（不用就别设）
# export JUMPSERVER_TOKEN="******"
