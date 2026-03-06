#!/usr/bin/env bash
set -euo pipefail

# DEPRECATED:
# This script used to create a minimal bigdata test stack.
# It is kept for backward compatibility and now redirects to:
#   ./scritps/bigdata_init_ansible_prod_soso_apne1.sh
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "[WARN] deprecated: use ./scritps/bigdata_init_ansible_prod_soso_apne1.sh instead." >&2
exec bash "${SCRIPT_DIR}/bigdata_init_ansible_prod_soso_apne1.sh" "$@"

ENV_NAME="prod-soso"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
run_tg() { local dir="$1"; shift; ( cd "$dir" && TG_NON_INTERACTIVE=true terragrunt "$@" ); }

SKIP_HADOOP=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-hadoop)
      SKIP_HADOOP=1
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

SG_DIR="${BASE}/bigdata/security_groups"
IAM_DIR="${BASE}/bigdata/iam/ansible_instance_profile"
ANSIBLE_DIR="${BASE}/bigdata/ec2/ansible"
HADOOP_DIR="${BASE}/bigdata/ec2/aws-hadoop"

log "==> bigdata security groups (apply)"
run_tg "$SG_DIR" init -input=false
run_tg "$SG_DIR" apply -auto-approve

log "==> bigdata ansible IAM instance profile (apply)"
run_tg "$IAM_DIR" init -input=false
run_tg "$IAM_DIR" apply -auto-approve

log "==> bigdata ansible EC2 (apply)"
run_tg "$ANSIBLE_DIR" init -input=false
run_tg "$ANSIBLE_DIR" apply -auto-approve

if [[ "$SKIP_HADOOP" -eq 1 ]]; then
  log "Skipping Hadoop EC2 (--skip-hadoop)"
else
  log "==> bigdata aws-hadoop EC2 (apply)"
  run_tg "$HADOOP_DIR" init -input=false
  run_tg "$HADOOP_DIR" apply -auto-approve
fi

log "All done."

