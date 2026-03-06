#!/usr/bin/env bash
set -euo pipefail

# Jumpserver prune script:
# - Compare Jumpserver assets under managed node prefixes
# - Delete assets that are missing from AWS (i.e. EC2 already destroyed)
#
# Safety:
# - Default is DRY-RUN (no deletion)
# - Add --apply to actually delete
#
# Prerequisites:
# - export AWS_REGIONS=ap-northeast-1
# - export JUMPSERVER_URL=...
# - export JUMPSERVER_TOKEN=... (or JUMPSERVER_ACCESS_KEY/JUMPSERVER_SECRET_KEY)
#
# Optional filters (same as jumpserver_sync.py):
# - export TAG_ENV=prod
# - export ONLY_RUNNING=true|false
#
# Examples:
#   ./scritps/jumpserver_prune_missing.sh
#   ./scritps/jumpserver_prune_missing.sh --apply
#   ./scritps/jumpserver_prune_missing.sh --apply --limit 20
#   ./scritps/jumpserver_prune_missing.sh --prefix "/DEFAULT/soso/bigdata"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${SCRIPT_DIR}/jumpserver_sync.py"

APPLY=0
LIMIT=200
PREFIXES=()

die() {
  echo "[ERROR] $*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply)
      APPLY=1
      shift
      ;;
    --limit)
      LIMIT="${2:-}"
      [[ -n "$LIMIT" ]] || die "--limit requires a number"
      shift 2
      ;;
    --prefix)
      p="${2:-}"
      [[ -n "$p" ]] || die "--prefix requires a value"
      PREFIXES+=("$p")
      shift 2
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

[[ -f "$PY" ]] || die "python script not found: $PY"

ARGS=( "--prune-missing" "--prune-limit" "$LIMIT" )
if [[ "$APPLY" -eq 1 ]]; then
  ARGS+=( "--prune-apply" )
fi
for p in "${PREFIXES[@]:-}"; do
  ARGS+=( "--prune-prefix" "$p" )
done

exec python3 "$PY" "${ARGS[@]}"

