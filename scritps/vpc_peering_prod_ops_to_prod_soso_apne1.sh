#!/usr/bin/env bash
set -euo pipefail

# Create/Update VPC peering + bidirectional routes between:
# - prod-ops VPC (shared-infa/terraform/prod-ops/ap-northeast-1/network/vpc)
# - prod-soso VPC (shared-infa/terraform/prod-soso/ap-northeast-1/network/vpc)
#
# It applies 3 terragrunt modules in order:
# 1) prod-ops/ap-northeast-1/network/vpc_peering/prod-ops-to-prod-soso
# 2) prod-ops/ap-northeast-1/network/vpc_peering_routes/prod-ops-to-prod-soso
# 3) prod-ops/ap-northeast-1/network/vpc_peering_routes/prod-soso-to-prod-ops
#
# Usage:
#   ./scritps/vpc_peering_prod_ops_to_prod_soso_apne1.sh
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

BASE="${REPO_ROOT}/shared-infa/terraform/prod-ops/ap-northeast-1/network"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
run_tg() { local dir="$1"; shift; ( cd "$dir" && TG_NON_INTERACTIVE=true terragrunt "$@" ); }

need_cmd terragrunt
need_cmd terraform
need_cmd aws

log "Repo root: ${REPO_ROOT}"
log "Checking AWS identity..."
aws sts get-caller-identity >/dev/null

PEERING_DIR="${BASE}/vpc_peering/prod-ops-to-prod-soso"
ROUTE_OPS_TO_SOSO_DIR="${BASE}/vpc_peering_routes/prod-ops-to-prod-soso"
ROUTE_SOSO_TO_OPS_DIR="${BASE}/vpc_peering_routes/prod-soso-to-prod-ops"

log "==> 1) VPC peering (auto_accept=true, DNS resolution enabled)"
run_tg "$PEERING_DIR" init -input=false
run_tg "$PEERING_DIR" apply -auto-approve

log "==> 2) Routes: prod-ops -> prod-soso"
run_tg "$ROUTE_OPS_TO_SOSO_DIR" init -input=false
run_tg "$ROUTE_OPS_TO_SOSO_DIR" apply -auto-approve

log "==> 3) Routes: prod-soso -> prod-ops"
run_tg "$ROUTE_SOSO_TO_OPS_DIR" init -input=false
run_tg "$ROUTE_SOSO_TO_OPS_DIR" apply -auto-approve

log "All done."

