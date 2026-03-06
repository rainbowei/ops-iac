#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y docker.io docker-compose-v2

systemctl enable docker
systemctl restart docker

mkdir -p /opt/crawlab
mkdir -p /data/crawlab/master /data/crawlab/log /data/crawlab/mongo/data/db

printf '%s' '${crawlab_compose_yaml_b64}' | base64 -d > /opt/crawlab/docker-compose.yaml

# Start stack once during bootstrap.
docker compose -f /opt/crawlab/docker-compose.yaml up -d

# Ensure stack is brought up after reboot.
cat > /etc/systemd/system/crawlab-compose.service <<'SERVICE'
[Unit]
Description=Crawlab Docker Compose Stack
Requires=docker.service
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=/opt/crawlab
ExecStart=/usr/bin/docker compose -f /opt/crawlab/docker-compose.yaml up -d
ExecStop=/usr/bin/docker compose -f /opt/crawlab/docker-compose.yaml down
TimeoutStartSec=0

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload
systemctl enable crawlab-compose.service
