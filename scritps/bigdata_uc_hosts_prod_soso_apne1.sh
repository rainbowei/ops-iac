#!/usr/bin/env bash
set -euo pipefail

# DEPRECATED:
# This script is kept for backward compatibility and now redirects to:
#   ./scritps/bigdata_aws_hosts_prod_soso_apne1.sh
#
# Prerequisites:
# - ./scritps/network_prod_soso_apne1.sh has been applied
# - AWS creds are configured on this host
#
# Usage:
#   ./scritps/bigdata_uc_hosts_prod_soso_apne1.sh
#   ./scritps/bigdata_uc_hosts_prod_soso_apne1.sh --destroy
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "[WARN] deprecated: use ./scritps/bigdata_aws_hosts_prod_soso_apne1.sh instead." >&2
exec bash "${SCRIPT_DIR}/bigdata_aws_hosts_prod_soso_apne1.sh" "$@"

ENV_NAME="prod-soso"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

DO_DESTROY=0

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
run_tg() { local dir="$1"; shift; ( cd "$dir" && TG_NON_INTERACTIVE=true terragrunt "$@" ); }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --destroy) DO_DESTROY=1; shift ;;
    -h|--help) sed -n '1,120p' "$0"; exit 0 ;;
    *) die "unknown arg: $1" ;;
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

SG_DIR="${BASE}/bigdata/security_groups"
HADOOP_DIR="${BASE}/bigdata/ec2/aws-hadoop"
STARROCKS_DIR="${BASE}/bigdata/ec2/aws-starrocks"

ACTION="apply"
if [[ "$DO_DESTROY" -eq 1 ]]; then
  ACTION="destroy"
fi

log "==> bigdata security groups (${ACTION})"
run_tg "$SG_DIR" init -input=false
run_tg "$SG_DIR" "${ACTION}" -auto-approve

log "==> aws-hadoop EC2 (${ACTION})"
run_tg "$HADOOP_DIR" init -input=false
run_tg "$HADOOP_DIR" "${ACTION}" -auto-approve

log "==> aws-starrocks EC2 (${ACTION})"
run_tg "$STARROCKS_DIR" init -input=false
run_tg "$STARROCKS_DIR" "${ACTION}" -auto-approve

log "All done."

