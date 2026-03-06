#!/usr/bin/env bash
set -euo pipefail

# Yunshu bootstrap/update/rebuild for:
# shared-infa/terraform/prod-ops/ap-northeast-1
#
# What it does:
# - create/update Yunshu EC2 instance in devops-02 subnet
#
# Prerequisites (run once per new env):
# - base network/backend: use ./scritps/network_prod_ops_apne1.sh
#
# Usage:
#   ./scritps/yunshu_prod_ops_apne1.sh
#   ./scritps/yunshu_prod_ops_apne1.sh --rebuild
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-ops"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

DO_REBUILD=0
SKIP_SG=0

log() {
  printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2
}

die() {
  log "ERROR: $*"
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

run_tg() {
  local dir="$1"
  shift
  ( cd "$dir" && TG_NON_INTERACTIVE=true terragrunt "$@" )
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rebuild)
      DO_REBUILD=1
      shift
      ;;
    --skip-sg)
      SKIP_SG=1
      shift
      ;;
    -h|--help)
      sed -n '1,120p' "$0"
      exit 0
      ;;
    *)
      die "unknown arg: $1"
      ;;
  esac
done

need_cmd terragrunt
need_cmd terraform
need_cmd aws

log "Repo root: ${REPO_ROOT}"
log "Target: ${REGION_DIR}"

log "Checking AWS identity..."
aws sts get-caller-identity >/dev/null

BASE="${REPO_ROOT}/${REGION_DIR}"
YUNSHU_DIR="${BASE}/devops-02/ec2/yunshu"
SG_DIR="${BASE}/security_groups"

if [[ "$SKIP_SG" -eq 0 ]]; then
  log "==> security groups (apply, ensure yunshu SG exists)"
  run_tg "$SG_DIR" init -input=false
  run_tg "$SG_DIR" apply -auto-approve
else
  log "Skipping security groups apply (--skip-sg)"
fi

log "==> yunshu EC2 (init)"
run_tg "$YUNSHU_DIR" init -input=false

if [[ "$DO_REBUILD" -eq 1 ]]; then
  log "==> yunshu EC2 (force replace: aws_instance.this[\"yunshu-01\"])"
  run_tg "$YUNSHU_DIR" apply -auto-approve -replace='aws_instance.this["yunshu-01"]'
else
  log "==> yunshu EC2 (apply)"
  run_tg "$YUNSHU_DIR" apply -auto-approve
fi

log "All done."

