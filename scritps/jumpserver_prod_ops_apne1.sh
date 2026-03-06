#!/usr/bin/env bash
set -euo pipefail

# Jumpserver bootstrap/update/rebuild (internal ALB + private DNS) for:
# shared-infa/terraform/prod-ops/ap-northeast-1
#
# What it does (in order):
# - jumpserver EC2
# - internal ALB -> jumpserver
# - Route53 private DNS alias -> Jumpserver ALB [optional]
#
# Prerequisites (run once per new env):
# - network/backend: use ./scritps/network_prod_ops_apne1.sh
#
# Usage examples:
#   ./scritps/jumpserver_prod_ops_apne1.sh
#   ./scritps/jumpserver_prod_ops_apne1.sh --no-route53
#   ./scritps/jumpserver_prod_ops_apne1.sh --rebuild
#   ./scritps/jumpserver_prod_ops_apne1.sh --destroy       # destroy (Route53 -> ALB -> EC2)
#   ./scritps/jumpserver_prod_ops_apne1.sh --only-ec2
#   ./scritps/jumpserver_prod_ops_apne1.sh --only-alb
#   ./scritps/jumpserver_prod_ops_apne1.sh --only-route53
#
# Docs:
#   See ./scritps/README.md

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-ops"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

NO_ROUTE53=0
DO_REBUILD=0
DO_DESTROY=0
ONLY_EC2=0
ONLY_ALB=0
ONLY_ROUTE53=0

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
  # Use env var for broad compatibility across terragrunt versions
  ( cd "$dir" && TERRAGRUNT_NON_INTERACTIVE=true terragrunt "$@" )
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

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-route53)
      NO_ROUTE53=1
      shift
      ;;
    --rebuild)
      DO_REBUILD=1
      shift
      ;;
    --destroy)
      DO_DESTROY=1
      shift
      ;;
    --only-ec2)
      ONLY_EC2=1
      shift
      ;;
    --only-alb)
      ONLY_ALB=1
      shift
      ;;
    --only-route53)
      ONLY_ROUTE53=1
      shift
      ;;
    -h|--help)
      sed -n '1,110p' "$0"
      exit 0
      ;;
    *)
      die "unknown arg: $1"
      ;;
  esac
done

if [[ "$ONLY_EC2" -eq 1 && ( "$ONLY_ALB" -eq 1 || "$ONLY_ROUTE53" -eq 1 ) ]]; then
  die "cannot combine --only-ec2 with other --only-* flags"
fi
if [[ "$ONLY_ALB" -eq 1 && ( "$ONLY_EC2" -eq 1 || "$ONLY_ROUTE53" -eq 1 ) ]]; then
  die "cannot combine --only-alb with other --only-* flags"
fi
if [[ "$ONLY_ROUTE53" -eq 1 && ( "$ONLY_EC2" -eq 1 || "$ONLY_ALB" -eq 1 ) ]]; then
  die "cannot combine --only-route53 with other --only-* flags"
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

JUMPSERVER_DIR="${BASE}/devops-01/ec2/jumpserver"
ALB_DIR="${BASE}/public/alb/jumpserver"
R53_DIR="${BASE}/route53/jumpserver"

# Jumpserver-only flow (assumes base network/backend already bootstrapped)
run_step_init "jumpserver EC2" "$JUMPSERVER_DIR"
run_step_init "jumpserver ALB" "$ALB_DIR"
if [[ "$NO_ROUTE53" -eq 0 ]]; then
  run_step_init "route53 (jumpserver)" "$R53_DIR"
fi

#
# Destroy flow (reverse dependency order):
# Route53 -> ALB -> EC2
#
if [[ "$DO_DESTROY" -eq 1 ]]; then
  if [[ "$ONLY_ROUTE53" -eq 1 ]]; then
    [[ "$NO_ROUTE53" -eq 1 ]] && die "cannot use --only-route53 with --no-route53"
    run_step_destroy "route53 (jumpserver)" "$R53_DIR"
    log "All done."
    exit 0
  fi
  if [[ "$ONLY_ALB" -eq 1 ]]; then
    run_step_destroy "jumpserver ALB" "$ALB_DIR"
    log "All done."
    exit 0
  fi
  if [[ "$ONLY_EC2" -eq 1 ]]; then
    run_step_destroy "jumpserver EC2" "$JUMPSERVER_DIR"
    log "All done."
    exit 0
  fi

  if [[ "$NO_ROUTE53" -eq 0 ]]; then
    run_step_destroy "route53 (jumpserver)" "$R53_DIR"
  else
    log "Skipping Route53 destroy (--no-route53)"
  fi
  run_step_destroy "jumpserver ALB" "$ALB_DIR"
  run_step_destroy "jumpserver EC2" "$JUMPSERVER_DIR"
  log "All done."
  exit 0
fi

if [[ "$ONLY_ROUTE53" -eq 0 && "$ONLY_ALB" -eq 0 ]]; then
  if [[ "$DO_REBUILD" -eq 1 ]]; then
    log "Forcing Jumpserver instance replacement: aws_instance.this[\"jumpserver01\"]"
    run_step_apply "jumpserver EC2 (force replace)" "$JUMPSERVER_DIR" -replace='aws_instance.this["jumpserver01"]'
  else
    run_step_apply "jumpserver EC2 (apply)" "$JUMPSERVER_DIR"
  fi
fi

if [[ "$ONLY_ROUTE53" -eq 0 && "$ONLY_EC2" -eq 0 ]]; then
  run_step_apply "jumpserver ALB (refresh target attachment)" "$ALB_DIR"
fi

if [[ "$NO_ROUTE53" -eq 1 || "$ONLY_EC2" -eq 1 || "$ONLY_ALB" -eq 1 ]]; then
  log "Skipping Route53 (--no-route53 or not selected)"
  log "All done."
  exit 0
fi

run_step_apply "route53 (jumpserver)" "$R53_DIR"
log "All done."

