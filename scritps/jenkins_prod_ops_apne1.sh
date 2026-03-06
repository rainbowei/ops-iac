#!/usr/bin/env bash
set -euo pipefail

# Jenkins bootstrap/update/rebuild for:
# shared-infa/terraform/prod-ops/ap-northeast-1
#
# What it can do:
# - bootstrap/update Jenkins EC2 + internal ALB -> Jenkins
# - (optional) Route53 private DNS alias -> Jenkins ALB
# - force rebuild the Jenkins EC2 instance (aws_instance.this["jenkins-01"]) and then refresh ALB target attachment
#
# Usage:
#   ./scritps/jenkins_prod_ops_apne1.sh                 # bootstrap/update (no forced rebuild)
#   ./scritps/jenkins_prod_ops_apne1.sh --rebuild       # force replace EC2 then refresh ALB
#   ./scritps/jenkins_prod_ops_apne1.sh --destroy       # destroy (Route53 -> ALB -> EC2 -> IAM)
#   ./scritps/jenkins_prod_ops_apne1.sh --only-ec2
#   ./scritps/jenkins_prod_ops_apne1.sh --only-alb
#   ./scritps/jenkins_prod_ops_apne1.sh --only-route53
#   ./scritps/jenkins_prod_ops_apne1.sh --no-route53
#
# Docs:
#   See ./scritps/README.md

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_NAME="prod-ops"
REGION_DIR="shared-infa/terraform/${ENV_NAME}/ap-northeast-1"

DO_REBUILD=0
DO_DESTROY=0
ONLY_EC2=0
ONLY_ALB=0
ONLY_ROUTE53=0
NO_ROUTE53=0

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

validate_jenkins_settings_xml() {
  local settings_file="$1"
  [[ -f "$settings_file" ]] || die "missing Maven settings.xml: $settings_file"

  local size
  size="$(wc -c <"$settings_file" | tr -d '[:space:]')"
  [[ "${size:-0}" -ge 100 ]] || die "Maven settings.xml looks empty (${size:-0} bytes): $settings_file"

  grep -q "<settings" "$settings_file" || die "Maven settings.xml missing <settings> root tag: $settings_file"
}

run_tg() {
  local dir="$1"
  shift
  # Use env var for broad compatibility across terragrunt versions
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

destroy_jenkins_ec2_keep_data_volume() {
  # Jenkins EC2 module contains a protected data EBS volume (prevent_destroy=true).
  # So we only destroy the instance + ENI + attachment, and keep the data volume.
  # This makes "destroy EC2" behave like "terminate instance" (data persists).
  local dir="$1"
  log "==> jenkins EC2 (destroy instance only; keep data volume)"
  run_tg "$dir" init -input=false
  run_tg "$dir" destroy -auto-approve \
    -target='aws_volume_attachment.extra["jenkins-01-data"]' \
    -target='aws_instance.this["jenkins-01"]' \
    -target='aws_network_interface.main["jenkins-01"]'
  log "<== jenkins EC2 destroy done (data volume kept)"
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
    --no-route53)
      NO_ROUTE53=1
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
JENKINS_IAM_DIR="${BASE}/devops-01/iam/jenkins_instance_profile"
JENKINS_DIR="${BASE}/devops-01/ec2/jenkins"
JENKINS_ALB_DIR="${BASE}/public/alb/jenkins"
R53_JENKINS_DIR="${BASE}/route53/jenkins"
JENKINS_SETTINGS_XML="${JENKINS_DIR}/settings.xml"

run_step_init "jenkins IAM instance profile" "$JENKINS_IAM_DIR"
run_step_init "jenkins EC2" "$JENKINS_DIR"
run_step_init "jenkins ALB" "$JENKINS_ALB_DIR"

if [[ "$NO_ROUTE53" -eq 0 ]]; then
  run_step_init "route53 (jenkins)" "$R53_JENKINS_DIR"
fi

#
# Destroy flow (reverse dependency order):
# Route53 -> ALB -> EC2 -> IAM
#
if [[ "$DO_DESTROY" -eq 1 ]]; then
  if [[ "$ONLY_ROUTE53" -eq 1 ]]; then
    [[ "$NO_ROUTE53" -eq 1 ]] && die "cannot use --only-route53 with --no-route53"
    run_step_destroy "route53 (jenkins)" "$R53_JENKINS_DIR"
    log "All done."
    exit 0
  fi
  if [[ "$ONLY_ALB" -eq 1 ]]; then
    run_step_destroy "jenkins ALB" "$JENKINS_ALB_DIR"
    log "All done."
    exit 0
  fi
  if [[ "$ONLY_EC2" -eq 1 ]]; then
    destroy_jenkins_ec2_keep_data_volume "$JENKINS_DIR"
    log "All done."
    exit 0
  fi

  if [[ "$NO_ROUTE53" -eq 0 ]]; then
    run_step_destroy "route53 (jenkins)" "$R53_JENKINS_DIR"
  else
    log "Skipping Route53 destroy (--no-route53)"
  fi
  run_step_destroy "jenkins ALB" "$JENKINS_ALB_DIR"
  destroy_jenkins_ec2_keep_data_volume "$JENKINS_DIR"
  run_step_destroy "jenkins IAM instance profile" "$JENKINS_IAM_DIR"
  log "All done."
  exit 0
fi

# Guard against empty template injection:
# If settings.xml is empty during apply/rebuild, user-data will render an empty file on instance.
if [[ "$ONLY_ROUTE53" -eq 0 && "$ONLY_ALB" -eq 0 ]]; then
  validate_jenkins_settings_xml "$JENKINS_SETTINGS_XML"
fi

if [[ "$ONLY_ROUTE53" -eq 0 && "$ONLY_ALB" -eq 0 ]]; then
  run_step_apply "jenkins IAM instance profile (apply)" "$JENKINS_IAM_DIR"
  if [[ "$DO_REBUILD" -eq 1 ]]; then
    log "Forcing Jenkins instance replacement: aws_instance.this[\"jenkins-01\"]"
    run_step_apply "jenkins EC2 (force replace)" "$JENKINS_DIR" -replace='aws_instance.this["jenkins-01"]'
  else
    run_step_apply "jenkins EC2 (apply)" "$JENKINS_DIR"
  fi
fi

if [[ "$ONLY_ROUTE53" -eq 0 && "$ONLY_EC2" -eq 0 ]]; then
  run_step_apply "jenkins ALB (refresh target attachment)" "$JENKINS_ALB_DIR"
fi

if [[ "$NO_ROUTE53" -eq 1 || "$ONLY_EC2" -eq 1 || "$ONLY_ALB" -eq 1 ]]; then
  log "Skipping Route53 (--no-route53 or not selected)"
  log "All done."
  exit 0
fi

run_step_apply "route53 (jenkins)" "$R53_JENKINS_DIR"

log "All done."

