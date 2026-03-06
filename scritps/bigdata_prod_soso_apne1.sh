#!/usr/bin/env bash
set -euo pipefail

# Bigdata infra bootstrap for prod-soso ap-northeast-1
# - security groups
# - EC2 groups: ansible / hadoop01 / hadoop02 / starrocks / dolphin / datamart / collector / sync
#
# Prerequisites:
# - ./scritps/network_prod_soso_apne1.sh has been applied
# - AWS creds are configured on this host
#
# Usage:
#   ./scritps/bigdata_prod_soso_apne1.sh
#   ./scritps/bigdata_prod_soso_apne1.sh --only-sg
#   ./scritps/bigdata_prod_soso_apne1.sh --only-ec2
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-soso"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

ONLY_SG=0
ONLY_EC2=0

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
run_tg() { local dir="$1"; shift; ( cd "$dir" && TG_NON_INTERACTIVE=true terragrunt "$@" ); }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --only-sg) ONLY_SG=1; shift ;;
    --only-ec2) ONLY_EC2=1; shift ;;
    -h|--help) sed -n '1,120p' "$0"; exit 0 ;;
    *) die "unknown arg: $1" ;;
  esac
done

if [[ "$ONLY_SG" -eq 1 && "$ONLY_EC2" -eq 1 ]]; then
  die "cannot use --only-sg and --only-ec2 together"
fi

need_cmd terragrunt
need_cmd terraform
need_cmd aws

log "Repo root: ${REPO_ROOT}"
log "Target: ${REGION_DIR}"

log "Checking AWS identity..."
aws sts get-caller-identity >/dev/null

BASE="${REPO_ROOT}/${REGION_DIR}"

SG_DIR="${BASE}/bigdata/security_groups"

EC2_DIRS=(
  "${BASE}/bigdata/ec2/ansible"
  "${BASE}/bigdata/ec2/hadoop01"
  "${BASE}/bigdata/ec2/hadoop02"
  "${BASE}/bigdata/ec2/starrocks"
  "${BASE}/bigdata/ec2/dolphin"
  "${BASE}/bigdata/ec2/datamart"
  "${BASE}/bigdata/ec2/collector"
  "${BASE}/bigdata/ec2/sync/rsync"
  "${BASE}/bigdata/ec2/sync/kafka-sync"
)

if [[ "$ONLY_EC2" -eq 0 ]]; then
  log "==> bigdata security groups (apply)"
  run_tg "$SG_DIR" init -input=false
  run_tg "$SG_DIR" apply -auto-approve
fi

if [[ "$ONLY_SG" -eq 0 ]]; then
  for d in "${EC2_DIRS[@]}"; do
    log "==> EC2 apply: ${d#${REPO_ROOT}/}"
    run_tg "$d" init -input=false
    run_tg "$d" apply -auto-approve
  done
fi

log "All done."

