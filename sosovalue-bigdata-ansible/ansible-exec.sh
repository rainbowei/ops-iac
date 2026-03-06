#!/bin/bash
################################################################################
# 包装 ansible 命令，通过全局环境配置和动态库存实现多环境部署
#===============================================================================
# 用法示例:
#   ./ansible-exec.sh --env test zookeeper copy src=/tmp/test.tar.gz dest=/tmp/
################################################################################

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

function usage() {
  echo "使用：$0 [--env <environment>] <hosts> <module> <args>"
  echo "- 例如："
  echo "    $0 --env prod zookeeper copy src=/tmp/test.tar.gz dest=/tmp/"
  echo "    $0 zookeeper copy src=/tmp/test.tar.gz dest=/tmp/ (默认环境：test)"
  echo "    $0 zookeeper shell rm -rf /tmp/test.txt (默认环境：test)"
  exit 1
}

# 默认环境：test
ENVIRONMENT="test"
HOSTS=""
MODULE=""
ARGS=""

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

# 先解析参数
while [[ $# -gt 0 ]]; do
  case "$1" in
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
    *)
      if [[ -z "$HOSTS" ]]; then
        HOSTS="$1"
      elif [[ -z "$MODULE" ]]; then
        MODULE="$1"
      else
        ARGS="$ARGS $1"
      fi
      shift
      ;;
  esac
done

# 参数校验
if [[ -z "$HOSTS" || -z "$MODULE" ]]; then
  echo "错误：缺少必要参数 <hosts> <module>"
  usage
fi

# 设置目标环境变量
export TARGET_ENV="$ENVIRONMENT"
export TARGET_BASE="$BASE"

# 去掉 ARGS 开头空格
ARGS=$(echo "$ARGS" | sed 's/^ *//')

if [ -z "$HOSTS" ] || [ -z "$MODULE" ]; then
  usage
fi

echo "开始在【$ENVIRONMENT】环境中执行任务【$ARGS】..."
ansible $HOSTS -i ${SCRIPT_DIR}/inventory/hosts.py -m $MODULE -a "$ARGS"
