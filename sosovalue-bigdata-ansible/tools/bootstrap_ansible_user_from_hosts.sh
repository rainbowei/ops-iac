#!/usr/bin/env bash
set -euo pipefail

# Bootstrap ansible user on target hosts listed in environments/prod-soso/hosts.yml:
# - create group/user: ansible
# - passwordless sudo
# - push controller's /home/ansible/.ssh/id_rsa.pub into authorized_keys
#
# This script requires you can SSH to targets using an initial user (e.g. ubuntu) + key.
#
# Usage:
#   ./tools/bootstrap_ansible_user_from_hosts.sh --ssh-user ubuntu --ssh-key /path/to/key.pem
#   HOSTS_FILE=./environments/prod-soso/hosts.yml ./tools/bootstrap_ansible_user_from_hosts.sh --ssh-user ubuntu --ssh-key /path/to/key.pem
#

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

HOSTS_FILE="${HOSTS_FILE:-${PROJECT_DIR}/environments/prod-soso/hosts.yml}"
SSH_USER=""
SSH_KEY=""

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ssh-user) SSH_USER="${2:-}"; shift 2 ;;
    --ssh-key) SSH_KEY="${2:-}"; shift 2 ;;
    -h|--help)
      sed -n '1,160p' "$0"
      exit 0
      ;;
    *)
      die "unknown arg: $1"
      ;;
  esac
done

[[ -n "${SSH_USER}" ]] || die "--ssh-user is required (e.g. ubuntu)"
[[ -n "${SSH_KEY}" ]] || die "--ssh-key is required (path to private key)"
[[ -f "${SSH_KEY}" ]] || die "ssh key not found: ${SSH_KEY}"
[[ -f "${HOSTS_FILE}" ]] || die "hosts file not found: ${HOSTS_FILE}"

# Ensure controller has ansible user keypair
if ! id ansible >/dev/null 2>&1; then
  die "controller missing local user 'ansible' (create it first, or run on the ansible control host)"
fi

if [[ ! -f /home/ansible/.ssh/id_rsa.pub ]]; then
  log "Generating /home/ansible/.ssh/id_rsa ..."
  sudo -u ansible mkdir -p /home/ansible/.ssh
  sudo -u ansible ssh-keygen -t rsa -b 2048 -N "" -f /home/ansible/.ssh/id_rsa
fi

PUBKEY="$(cat /home/ansible/.ssh/id_rsa.pub)"
[[ -n "${PUBKEY}" ]] || die "failed to read /home/ansible/.ssh/id_rsa.pub"

# Extract unique IPs from hosts.yml
mapfile -t IPS < <(grep -E '^\s*ansible_host:\s*' "${HOSTS_FILE}" | awk '{print $2}' | sort -u)
[[ "${#IPS[@]}" -gt 0 ]] || die "no ansible_host entries found in ${HOSTS_FILE}"

log "Found ${#IPS[@]} target hosts in ${HOSTS_FILE}"

for ip in "${IPS[@]}"; do
  log "Bootstrap ansible user on ${ip} (via ${SSH_USER})"
  ssh -o StrictHostKeyChecking=accept-new -i "${SSH_KEY}" "${SSH_USER}@${ip}" bash -s <<EOF
set -euo pipefail
sudo groupadd -f ansible
if ! id ansible >/dev/null 2>&1; then
  sudo useradd -m -s /bin/bash -g ansible ansible
fi
echo "ansible ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/ansible >/dev/null
sudo chmod 0640 /etc/sudoers.d/ansible
sudo mkdir -p /home/ansible/.ssh
echo '${PUBKEY}' | sudo tee /home/ansible/.ssh/authorized_keys >/dev/null
sudo chmod 0700 /home/ansible/.ssh
sudo chmod 0600 /home/ansible/.ssh/authorized_keys
sudo chown -R ansible:ansible /home/ansible/.ssh
EOF

  # verify
  ssh -o StrictHostKeyChecking=accept-new -i /home/ansible/.ssh/id_rsa "ansible@${ip}" "hostname && sudo whoami" >/dev/null
done

log "Done. You can now run ansible using ansible@ targets."

