#!/usr/bin/env bash
set -euo pipefail

# Crawler nodes lifecycle script for:
# shared-infa/terraform/prod-soso/ap-northeast-1/backend/ec2/crawler
#
# What it can do:
# - apply/update crawler master + workers
# - destroy crawler nodes
# - force rebuild (replace) crawler instances so user_data is re-run
#
# Usage:
#   ./scritps/crawler_prod_soso_apne1.sh
#   ./scritps/crawler_prod_soso_apne1.sh --rebuild
#   ./scritps/crawler_prod_soso_apne1.sh --destroy
#   ./scritps/crawler_prod_soso_apne1.sh --only-master
#   ./scritps/crawler_prod_soso_apne1.sh --only-worker
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-soso"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

DO_REBUILD=0
DO_DESTROY=0
ONLY_MASTER=0
ONLY_WORKER=0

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

run_step_init() {
  local name="$1"
  local dir="$2"
  log "==> ${name} (init)"
  [[ -d "$dir" ]] || die "directory not found: $dir"
  run_tg "$dir" init -input=false
}

run_step_apply() {
  local name="$1"
  local dir="$2"
  shift 2
  log "==> ${name} (apply)"
  [[ -d "$dir" ]] || die "directory not found: $dir"
  run_tg "$dir" apply -auto-approve "$@"
  log "<== ${name} done"
}

run_step_destroy() {
  local name="$1"
  local dir="$2"
  shift 2
  log "==> ${name} (destroy)"
  [[ -d "$dir" ]] || die "directory not found: $dir"
  run_tg "$dir" destroy -auto-approve "$@"
  log "<== ${name} done"
}

rebuild_module_instances() {
  local name="$1"
  local dir="$2"
  log "==> ${name} (rebuild instances)"
  run_step_init "$name" "$dir"

  local -a replace_args=()
  local -a instance_addrs=()

  # Build replace list dynamically from current Terraform state.
  mapfile -t instance_addrs < <(
    cd "$dir" && TG_NON_INTERACTIVE=true terragrunt state list 2>/dev/null | grep '^aws_instance\.this\[' || true
  )

  if [[ ${#instance_addrs[@]} -eq 0 ]]; then
    log "No aws_instance.this[*] found in state for ${name}; running normal apply."
    run_tg "$dir" apply -auto-approve
    log "<== ${name} done"
    return 0
  fi

  for addr in "${instance_addrs[@]}"; do
    replace_args+=("-replace=${addr}")
  done

  run_tg "$dir" apply -auto-approve "${replace_args[@]}"
  log "<== ${name} done"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --rebuild)
      DO_REBUILD=1
      shift
      ;;
    --destroy)
      DO_DESTROY=1
      shift
      ;;
    --only-master)
      ONLY_MASTER=1
      shift
      ;;
    --only-worker)
      ONLY_WORKER=1
      shift
      ;;
    -h|--help)
      sed -n '1,200p' "$0"
      exit 0
      ;;
    *)
      die "unknown arg: $1"
      ;;
  esac
done

if [[ "$ONLY_MASTER" -eq 1 && "$ONLY_WORKER" -eq 1 ]]; then
  die "cannot combine --only-master and --only-worker"
fi
if [[ "$DO_DESTROY" -eq 1 && "$DO_REBUILD" -eq 1 ]]; then
  die "cannot combine --destroy with --rebuild"
fi

need_cmd terragrunt
need_cmd terraform
need_cmd aws

log "Repo root: ${REPO_ROOT}"
log "Target: ${REGION_DIR}"

log "Checking AWS identity..."
aws sts get-caller-identity >/dev/null

BASE="${REPO_ROOT}/${REGION_DIR}"
MASTER_DIR="${BASE}/backend/ec2/crawler/crawler-master"
WORKER_DIR="${BASE}/backend/ec2/crawler/crawler-worker"

run_step_init "crawler master" "$MASTER_DIR"
run_step_init "crawler worker" "$WORKER_DIR"

if [[ "$DO_DESTROY" -eq 1 ]]; then
  if [[ "$ONLY_MASTER" -eq 1 ]]; then
    run_step_destroy "crawler master" "$MASTER_DIR"
    log "All done."
    exit 0
  fi
  if [[ "$ONLY_WORKER" -eq 1 ]]; then
    run_step_destroy "crawler worker" "$WORKER_DIR"
    log "All done."
    exit 0
  fi

  # Destroy workers first, then master.
  run_step_destroy "crawler worker" "$WORKER_DIR"
  run_step_destroy "crawler master" "$MASTER_DIR"
  log "All done."
  exit 0
fi

if [[ "$ONLY_WORKER" -eq 0 ]]; then
  if [[ "$DO_REBUILD" -eq 1 ]]; then
    rebuild_module_instances "crawler master" "$MASTER_DIR"
  else
    run_step_apply "crawler master" "$MASTER_DIR"
  fi
fi

if [[ "$ONLY_MASTER" -eq 0 ]]; then
  if [[ "$DO_REBUILD" -eq 1 ]]; then
    rebuild_module_instances "crawler worker" "$WORKER_DIR"
  else
    run_step_apply "crawler worker" "$WORKER_DIR"
  fi
fi

log "All done."
