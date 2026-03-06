#!/usr/bin/env bash
set -euo pipefail

# Bootstrap base network infra for:
# shared-infa/terraform/prod-ops/ap-northeast-1
#
# What it does (in order):
# - bootstrap tfstate backend (S3 + DynamoDB lock) [optional]
# - VPC + subnets
# - NAT gateway
# - security groups
# - Route53 private zone (foundation for jumpserver/jenkins private DNS) [optional]
#
# Usage examples:
#   ./scritps/network_prod_ops_apne1.sh
#   ./scritps/network_prod_ops_apne1.sh --skip-backend
#   ./scritps/network_prod_ops_apne1.sh --skip-private-zone
#   ./scritps/network_prod_ops_apne1.sh --only-backend
#   ./scritps/network_prod_ops_apne1.sh --only-vpc
#   ./scritps/network_prod_ops_apne1.sh --only-nat
#   ./scritps/network_prod_ops_apne1.sh --only-sg
#   ./scritps/network_prod_ops_apne1.sh --only-private-zone
#
# Docs:
#   See ./scritps/README.md

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-ops"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

SKIP_BACKEND=0
SKIP_PRIVATE_ZONE=0
ONLY_BACKEND=0
ONLY_VPC=0
ONLY_NAT=0
ONLY_SG=0
ONLY_PRIVATE_ZONE=0
FULL_RUN=0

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
  # TERRAGRUNT_NON_INTERACTIVE is deprecated; use TG_NON_INTERACTIVE for newer Terragrunt versions.
  ( cd "$dir" && TG_NON_INTERACTIVE=true terragrunt "$@" )
}

run_step() {
  local name="$1"
  local dir="$2"
  log "==> ${name}"
  [[ -d "$dir" ]] || die "directory not found: $dir"
  run_tg "$dir" init -input=false
  run_tg "$dir" apply -auto-approve
  log "<== ${name} done"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-backend)
      SKIP_BACKEND=1
      shift
      ;;
    --skip-private-zone)
      SKIP_PRIVATE_ZONE=1
      shift
      ;;
    --only-backend)
      ONLY_BACKEND=1
      shift
      ;;
    --only-vpc)
      ONLY_VPC=1
      shift
      ;;
    --only-nat)
      ONLY_NAT=1
      shift
      ;;
    --only-sg)
      ONLY_SG=1
      shift
      ;;
    --only-private-zone)
      ONLY_PRIVATE_ZONE=1
      shift
      ;;
    --full)
      FULL_RUN=1
      shift
      ;;
    -h|--help)
      sed -n '1,140p' "$0"
      exit 0
      ;;
    *)
      die "unknown arg: $1"
      ;;
  esac
done

only_cnt=$((ONLY_BACKEND + ONLY_VPC + ONLY_NAT + ONLY_SG + ONLY_PRIVATE_ZONE))
if [[ "$only_cnt" -gt 1 ]]; then
  die "cannot combine multiple --only-* flags"
fi

need_cmd terragrunt
need_cmd terraform
need_cmd aws

log "Repo root: ${REPO_ROOT}"
log "Target: ${REGION_DIR}"

log "Checking AWS identity..."
aws sts get-caller-identity >/dev/null

#
# DynamoDB lock table is typically shared per account/region.
# If it already exists, avoid trying to recreate it during bootstrap.
# You can still override explicitly by exporting CREATE_DYNAMODB_LOCK_TABLE=true/false.
#
if [[ -z "${CREATE_DYNAMODB_LOCK_TABLE:-}" ]]; then
  if aws dynamodb describe-table --region ap-northeast-1 --table-name terraform-locks >/dev/null 2>&1; then
    export CREATE_DYNAMODB_LOCK_TABLE=false
    log "Detected existing DynamoDB lock table terraform-locks; will reuse (CREATE_DYNAMODB_LOCK_TABLE=false)."
  else
    export CREATE_DYNAMODB_LOCK_TABLE=true
    log "DynamoDB lock table terraform-locks not found; will create (CREATE_DYNAMODB_LOCK_TABLE=true)."
  fi
else
  log "Using user-provided CREATE_DYNAMODB_LOCK_TABLE=${CREATE_DYNAMODB_LOCK_TABLE}"
fi

BASE="${REPO_ROOT}/${REGION_DIR}"

BOOTSTRAP_STATE_DIR="${BASE}/bootstrap/state"
VPC_DIR="${BASE}/network/vpc"
NAT_DIR="${BASE}/public/nat_gateway"
SG_DIR="${BASE}/security_groups"
PRIVATE_ZONE_DIR="${BASE}/route53/private_zone"

# Default (no special flags): full network bootstrap chain.
# When using --only-*, we run in "targeted mode" by default (skip other steps),
# unless you explicitly pass --full.
TARGETED_MODE=0
if [[ "$ONLY_BACKEND" -eq 1 || "$ONLY_VPC" -eq 1 || "$ONLY_NAT" -eq 1 || "$ONLY_SG" -eq 1 || "$ONLY_PRIVATE_ZONE" -eq 1 ]]; then
  TARGETED_MODE=1
fi
if [[ "$FULL_RUN" -eq 1 ]]; then
  TARGETED_MODE=0
fi

if [[ "$TARGETED_MODE" -eq 0 ]]; then
  if [[ "$SKIP_BACKEND" -eq 0 ]]; then
    run_step "0) bootstrap tfstate (S3 + DynamoDB lock)" "$BOOTSTRAP_STATE_DIR"
  else
    log "Skipping backend bootstrap (--skip-backend)"
  fi

  run_step "1) VPC + subnets" "$VPC_DIR"
  run_step "2) NAT gateway" "$NAT_DIR"
  run_step "3) security groups" "$SG_DIR"

  if [[ "$SKIP_PRIVATE_ZONE" -eq 1 ]]; then
    log "Skipping Route53 private zone (--skip-private-zone)"
  else
    run_step "4) Route53 private zone" "$PRIVATE_ZONE_DIR"
  fi

  log "All done."
  exit 0
fi

if [[ "$ONLY_BACKEND" -eq 1 ]]; then
  run_step "0) bootstrap tfstate (S3 + DynamoDB lock)" "$BOOTSTRAP_STATE_DIR"
  exit 0
fi
if [[ "$ONLY_VPC" -eq 1 ]]; then
  run_step "1) VPC + subnets" "$VPC_DIR"
  exit 0
fi
if [[ "$ONLY_NAT" -eq 1 ]]; then
  run_step "2) NAT gateway" "$NAT_DIR"
  exit 0
fi
if [[ "$ONLY_SG" -eq 1 ]]; then
  run_step "3) security groups" "$SG_DIR"
  exit 0
fi
if [[ "$ONLY_PRIVATE_ZONE" -eq 1 ]]; then
  run_step "4) Route53 private zone" "$PRIVATE_ZONE_DIR"
  exit 0
fi

die "unreachable"

