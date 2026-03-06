#!/bin/bash
################################################################################
# 包装 ansible-playbook 命令，通过全局环境配置和动态库存实现多环境部署
#===============================================================================
# 用法示例:
#   ./ansible.sh install --env prod hadoop
################################################################################

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

function usage() {
  echo "使用：$0 <command> [--env <environment>] <playbook>"
  echo "- 例如："
  echo "    $0 install --env prod hadoop"
  echo "    $0 install hadoop (默认环境：test)"
  exit 1
}

# 至少需要两个参数：command 和 playbook
if [ $# -lt 2 ]; then
  usage
fi

# 默认环境：test
ENVIRONMENT="test"
COMMAND="help"
BASE="/opt"
PLAYBOOK=""
VARIABLES=""

# 从配置文件加载默认参数（如果存在）
CONFIG_FILE="$HOME/.ansible/env.properties"
if [ -f "$CONFIG_FILE" ]; then
  while IFS='=' read -r key value; do
    key=$(echo "$key" | xargs)   # 去掉前后空格
    value=$(echo "$value" | xargs)
    [[ -z "$key" || "$key" == \#* ]] && continue  # 跳过注释和空行
    case "$key" in
      env)   ENVIRONMENT="$value" ;;
      base)  BASE="$value" ;;
      vars)  VARIABLES="$value" ;;
    esac
  done < "$CONFIG_FILE"
fi

# 解析剩余参数
while [[ $# -gt 0 ]]; do
  key="$1"
  case $key in
    --env)
      if [ -n "$2" ]; then
         ENVIRONMENT="$2"
         shift 2
      else
         echo "错误：--env [dev/test/prep/prod/aliyun]"
         usage
      fi
      ;;
    --base)
      if [ -n "$2" ]; then
         BASE="$2"
         shift 2
      else
         echo "错误：--base /path"
         usage
      fi
      ;;
    --vars)
      if [ -n "$2" ]; then
         VARIABLES="$2"
         shift 2
      else
         echo "错误：--vars 'k=v | {k: v}'"
         usage
      fi
      ;;
    install|start|stop|restart|clear|help)
      COMMAND=$1
      shift
      ;;
    *)
      PLAYBOOK="$1"
      shift
      ;;
  esac
done

if [ -z "$ENVIRONMENT" ] || [ -z "$PLAYBOOK" ]; then
  usage
fi

# 设置目标环境变量
export TARGET_ENV="$ENVIRONMENT"
export TARGET_BASE="$BASE"

echo "开始在【$ENVIRONMENT】环境中执行任务【$PLAYBOOK】..."
VAULT_PW_FILE="${BASE}/data/ansible/security"
VAULT_ARGS=""
if [ -f "${VAULT_PW_FILE}" ]; then
  VAULT_ARGS="--vault-password-file ${VAULT_PW_FILE}"
else
  echo "[WARN] vault password file not found: ${VAULT_PW_FILE} (will run without vault)" >&2
fi

# shellcheck disable=SC2086
ansible-playbook -i ${SCRIPT_DIR}/inventory/hosts.py "${SCRIPT_DIR}/playbooks/$COMMAND/${PLAYBOOK}.yml" \
  ${VAULT_ARGS} \
  -e "$VARIABLES"
