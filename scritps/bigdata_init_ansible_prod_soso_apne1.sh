#!/usr/bin/env bash
set -euo pipefail

# Bigdata init (prod-soso/ap-northeast-1) - ONLY init prerequisites for Ansible:
# - bigdata security groups
# - ansible IAM instance profile (role + policy + instance profile)
# - ansible control host EC2 (bigdata-ansible01)
#
# Note:
# - This script does NOT create any Hadoop/StarRocks/etc nodes.
# - Use ./scritps/bigdata_aws_hosts_prod_soso_apne1.sh to create the 8 hosts.
#
# Usage:
#   ./scritps/bigdata_init_ansible_prod_soso_apne1.sh
#   ./scritps/bigdata_init_ansible_prod_soso_apne1.sh --destroy
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-soso"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

DO_DESTROY=0

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
run_tg() { local dir="$1"; shift; ( cd "$dir" && TERRAGRUNT_NON_INTERACTIVE=true terragrunt "$@" ); }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --destroy) DO_DESTROY=1; shift ;;
    -h|--help) sed -n '1,160p' "$0"; exit 0 ;;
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
IAM_DIR="${BASE}/bigdata/iam/ansible_instance_profile"
ANSIBLE_DIR="${BASE}/bigdata/ec2/ansible"

ACTION="apply"
if [[ "$DO_DESTROY" -eq 1 ]]; then
  ACTION="destroy"
fi

# IMPORTANT:
# - Apply order: SG -> IAM -> EC2
# - Destroy order MUST be reversed: EC2 -> IAM -> SG
if [[ "$ACTION" == "destroy" ]]; then
  log "==> ansible EC2 (${ACTION})"
  run_tg "$ANSIBLE_DIR" init -input=false
  run_tg "$ANSIBLE_DIR" "${ACTION}" -auto-approve

  log "==> ansible IAM instance profile (${ACTION})"
  run_tg "$IAM_DIR" init -input=false
  run_tg "$IAM_DIR" "${ACTION}" -auto-approve

  log "==> bigdata security groups (${ACTION})"
  run_tg "$SG_DIR" init -input=false
  run_tg "$SG_DIR" "${ACTION}" -auto-approve
else
  log "==> bigdata security groups (${ACTION})"
  run_tg "$SG_DIR" init -input=false
  run_tg "$SG_DIR" "${ACTION}" -auto-approve

  log "==> ansible IAM instance profile (${ACTION})"
  run_tg "$IAM_DIR" init -input=false
  run_tg "$IAM_DIR" "${ACTION}" -auto-approve

  log "==> ansible EC2 (${ACTION})"
  run_tg "$ANSIBLE_DIR" init -input=false
  run_tg "$ANSIBLE_DIR" "${ACTION}" -auto-approve
fi

log "All done."

