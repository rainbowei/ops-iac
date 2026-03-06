#!/usr/bin/env bash
set -euo pipefail

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

usage() {
  cat >&2 <<'USAGE'
Usage:
  ecr_push.sh [--login-only] [--scan-on-push true|false] [--tag-mutability MUTABLE|IMMUTABLE] <image>

Example:
  ./scritps/ecr_push.sh 619071311647.dkr.ecr.ap-northeast-1.amazonaws.com/pre-soso/sosponge-ai:9fc165eb
  ./scritps/ecr_push.sh --login-only 619071311647.dkr.ecr.ap-northeast-1.amazonaws.com

Notes:
  - Use --login-only before docker build if your Dockerfile FROM pulls a private ECR image.
  - If the ECR repository does not exist, it will be created automatically.
  - Requires: aws, docker
USAGE
}

need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }

SCAN_ON_PUSH="true"
TAG_MUTABILITY="MUTABLE"
LOGIN_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --login-only)
      LOGIN_ONLY=1; shift ;;
    --scan-on-push)
      SCAN_ON_PUSH="${2:-}"; shift 2 ;;
    --tag-mutability)
      TAG_MUTABILITY="${2:-}"; shift 2 ;;
    -h|--help)
      usage; exit 0 ;;
    --)
      shift; break ;;
    -*)
      die "unknown flag: $1" ;;
    *)
      break ;;
  esac
done

IMAGE="${1:-}"
[[ -n "$IMAGE" ]] || { usage; die "missing image"; }

need_cmd aws
need_cmd docker

REGISTRY=""
REST=""

# Parse input:
# 1) Full image:
#    <account>.dkr.ecr.<region>.amazonaws.com/<repo>[:tag]
# 2) Registry only (login-only mode):
#    <account>.dkr.ecr.<region>.amazonaws.com
if [[ "$IMAGE" == */* ]]; then
  REGISTRY="${IMAGE%%/*}"
  REST="${IMAGE#*/}"
else
  REGISTRY="$IMAGE"
  REST=""
fi

ACCOUNT_ID="${REGISTRY%%.dkr.ecr.*}"
REGION_PART="${REGISTRY#*.dkr.ecr.}"
AWS_REGION="${REGION_PART%.amazonaws.com}"

[[ -n "$ACCOUNT_ID" && "$ACCOUNT_ID" =~ ^[0-9]{12}$ ]] || die "invalid ECR registry/account id: $REGISTRY"
[[ -n "$AWS_REGION" && "$AWS_REGION" != "$REGION_PART" ]] || die "invalid ECR registry/region: $REGISTRY"

REPO=""
TAG="latest"
FULL_IMAGE=""
if [[ -n "$REST" ]]; then
  # Determine repo + tag (default: latest)
  if [[ "$REST" == *:* && "${REST##*:}" != *"/"* ]]; then
    REPO="${REST%:*}"
    TAG="${REST##*:}"
  else
    REPO="$REST"
  fi
  [[ -n "$REPO" ]] || die "invalid repository in image: $IMAGE"
  FULL_IMAGE="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${REPO}:${TAG}"
fi

log "Target registry: $REGISTRY"
log "AWS region: $AWS_REGION"
if [[ -n "$REPO" ]]; then
  log "Repository: $REPO"
  log "Tag: $TAG"
fi

log "Logging in to ECR..."
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null

if [[ "$LOGIN_ONLY" -eq 1 ]]; then
  log "Login-only requested; skip docker push."
  exit 0
fi

[[ -n "$REPO" ]] || die "for push you must provide a full image including repository, e.g. ${REGISTRY}/myrepo:tag"

log "Ensuring ECR repository exists..."
if ! aws ecr describe-repositories --region "$AWS_REGION" --repository-names "$REPO" >/dev/null 2>&1; then
  log "Repository not found; creating: $REPO"
  aws ecr create-repository \
    --region "$AWS_REGION" \
    --repository-name "$REPO" \
    --image-scanning-configuration "scanOnPush=${SCAN_ON_PUSH}" \
    --image-tag-mutability "$TAG_MUTABILITY" \
    >/dev/null
fi

log "Pushing image: $FULL_IMAGE"
docker push "$FULL_IMAGE"

log "Done."

