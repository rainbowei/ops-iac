#!/usr/bin/env bash
set -euo pipefail

# Create AWS bigdata hosts in prod-soso/ap-northeast-1 private-bigdata subnet:
# - security groups (apply only; destroy is optional)
# - EC2: Hadoop(5) + StarRocks(3) (hostnames start with "aws-")
#
# Prerequisites:
# - ./scritps/network_prod_soso_apne1.sh has been applied
# - ./scritps/bigdata_init_ansible_prod_soso_apne1.sh has been applied (recommended)
# - AWS creds are configured on this host
#
# Usage:
#   ./scritps/bigdata_aws_hosts_prod_soso_apne1.sh
#   ./scritps/bigdata_aws_hosts_prod_soso_apne1.sh --destroy          # only destroy 8 hosts (recommended)
#   ./scritps/bigdata_aws_hosts_prod_soso_apne1.sh --destroy --sg      # destroy 8 hosts + bigdata security groups
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-soso"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

DO_DESTROY=0
DESTROY_SG=0

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
run_tg() {
  local dir="$1"; shift
  (
    cd "$dir"
    # Ensure we don't reuse stale sources
    rm -rf .terragrunt-cache || true
    if [[ "${TG_SUPPORTS_SOURCE_UPDATE:-0}" -eq 1 ]]; then
      TG_NON_INTERACTIVE=true terragrunt --terragrunt-source-update "$@"
    else
      TG_NON_INTERACTIVE=true terragrunt "$@"
    fi
  )
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --destroy) DO_DESTROY=1; shift ;;
    --sg) DESTROY_SG=1; shift ;;
    -h|--help) sed -n '1,140p' "$0"; exit 0 ;;
    *) die "unknown arg: $1" ;;
  esac
done

need_cmd terragrunt
need_cmd terraform
need_cmd aws

log "Repo root: ${REPO_ROOT}"
log "Target: ${REGION_DIR}"

# Terragrunt version compatibility: some older versions don't support --terragrunt-source-update
TG_SUPPORTS_SOURCE_UPDATE=0
if terragrunt --help 2>&1 | grep -q "terragrunt-source-update"; then
  TG_SUPPORTS_SOURCE_UPDATE=1
fi

# Keep runner repo in sync to avoid using outdated module code.
# Set SKIP_GIT_PULL=1 to disable.
if [[ "${SKIP_GIT_PULL:-0}" != "1" ]] && command -v git >/dev/null 2>&1 && [[ -d "${REPO_ROOT}/.git" ]]; then
  log "Syncing repo (git pull --rebase --ff-only)..."
  ( cd "$REPO_ROOT" && git pull --rebase --ff-only ) || die "git pull failed. Please fix repo sync or set SKIP_GIT_PULL=1 (not recommended)."
fi

log "Checking AWS identity..."
aws sts get-caller-identity >/dev/null

BASE="${REPO_ROOT}/${REGION_DIR}"

SG_DIR="${BASE}/bigdata/security_groups"
HADOOP_DIR="${BASE}/bigdata/ec2/aws-hadoop"
STARROCKS_DIR="${BASE}/bigdata/ec2/aws-starrocks"

# Avoid permission issues when different users run terragrunt (root/ubuntu) and it reuses .terragrunt-cache
export TG_DOWNLOAD_DIR="${TG_DOWNLOAD_DIR:-/tmp/terragrunt-cache}"
# Compatibility with some Terragrunt versions
export TERRAGRUNT_DOWNLOAD_DIR="${TERRAGRUNT_DOWNLOAD_DIR:-$TG_DOWNLOAD_DIR}"

ACTION="apply"
if [[ "$DO_DESTROY" -eq 1 ]]; then
  ACTION="destroy"
fi

if [[ "$ACTION" == "apply" ]]; then
  log "==> bigdata security groups (apply)"
  run_tg "$SG_DIR" init -input=false
  run_tg "$SG_DIR" apply -auto-approve
fi

log "==> aws-hadoop EC2 (${ACTION})"
run_tg "$HADOOP_DIR" init -input=false
run_tg "$HADOOP_DIR" "${ACTION}" -auto-approve

log "==> aws-starrocks EC2 (${ACTION})"
run_tg "$STARROCKS_DIR" init -input=false
run_tg "$STARROCKS_DIR" "${ACTION}" -auto-approve

if [[ "$ACTION" == "destroy" && "$DESTROY_SG" -eq 1 ]]; then
  log "==> bigdata security groups (destroy --sg)"
  run_tg "$SG_DIR" init -input=false
  run_tg "$SG_DIR" destroy -auto-approve
fi

log "All done."

