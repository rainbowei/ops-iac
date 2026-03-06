#!/usr/bin/env bash
set -euo pipefail

log() { echo "[$(date -Is)] $*"; }
die() { log "[ERROR] $*"; exit 1; }

retry() {
  # retry <max_attempts> <sleep_seconds> -- <cmd...>
  local max="$1"; shift
  local delay="$1"; shift
  [[ "$${1:-}" == "--" ]] && shift
  local n=1
  while true; do
    if "$@"; then return 0; fi
    if (( n >= max )); then return 1; fi
    log "[WARN] retry $n/$max failed: $* (sleep $delay"s")"
    sleep "$delay"
    n=$((n+1))
  done
}

setup_logging() {
  exec > >(tee -a /var/log/jenkins-bootstrap.log | logger -t jenkins-bootstrap -s 2>/dev/console) 2>&1
  log "user-data start"
}

init_vars() {
  export DEBIAN_FRONTEND=noninteractive
  export AWS_DEFAULT_REGION="ap-northeast-1"
  S3_BUCKET="soso-iac"
  S3_PREFIX="jenkins"
  MAVEN_REPO_KEY="$S3_PREFIX/maven/Repository.tar.gz"
  MAVEN_REPO_DIR="/data/project/jenkins/Repository"
  DATA_MOUNT="/data/apps/jenkins/data"
  DATA_DEVICE_NAME="/dev/sdf"
  JENKINS_VERSION="2.504.3"
  MAVEN_VERSION="3.8.6"
  JAVA8_VERSION="8u131"
}

ensure_jenkins_user() {
  getent group jenkins >/dev/null 2>&1 || groupadd --system jenkins || true
  id jenkins >/dev/null 2>&1 || useradd -m -s /bin/bash -g jenkins jenkins || true
}

apt_bootstrap() {
  apt-get update -y
  apt-get upgrade -y
  apt-get install -y software-properties-common
  add-apt-repository -y universe || true
  apt-get update -y
  apt-get install -y openjdk-17-jdk wget curl git tar unzip cron
}

install_awscli() {
  if command -v aws >/dev/null 2>&1; then
    aws --version || true
    return 0
  fi
  log "Installing awscli via apt..."
  if apt-get install -y awscli; then
    aws --version || true
    return 0
  fi
  log "[WARN] apt awscli unavailable; installing AWS CLI v2 from upstream..."
  curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
  unzip -q /tmp/awscliv2.zip -d /tmp
  /tmp/aws/install || true
  aws --version || true
}

get_instance_id() {
  local token
  token="$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" || true)"
  if [[ -n "$token" ]]; then
    curl -sS -H "X-aws-ec2-metadata-token: $token" http://169.254.169.254/latest/meta-data/instance-id
  else
    curl -sS http://169.254.169.254/latest/meta-data/instance-id
  fi
}

wait_volume_id() {
  local instance_id="$1"
  local vol_id
  vol_id="$(aws ec2 describe-volumes --filters Name=attachment.instance-id,Values="$instance_id" Name=attachment.device,Values="$DATA_DEVICE_NAME" --query 'Volumes[0].VolumeId' --output text 2>/dev/null || true)"
  [[ -n "$vol_id" && "$vol_id" != "None" ]] || return 1
  echo "$vol_id"
}

map_volume_to_device() {
  local vol_id="$1"
  local vol_nodash
  vol_nodash="$(echo "$vol_id" | tr -d '-')"
  local byid
  byid="$(ls -1 /dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_"$vol_nodash"* 2>/dev/null | head -n1 || true)"
  [[ -n "$byid" ]] || return 1
  readlink -f "$byid"
}

mount_data_disk() {
  mkdir -p "$DATA_MOUNT"

  local instance_id
  instance_id="$(get_instance_id)"
  log "Waiting for data volume attachment ($DATA_DEVICE_NAME) on instance $instance_id ..."

  local vol_id=""
  for _ in $(seq 1 60); do
    vol_id="$(wait_volume_id "$instance_id" || true)"
    [[ -n "$vol_id" ]] && break
    sleep 2
  done
  [[ -n "$vol_id" ]] || die "Cannot find attached volume id for $DATA_DEVICE_NAME (timeout)"

  local data_dev=""
  for _ in $(seq 1 60); do
    data_dev="$(map_volume_to_device "$vol_id" || true)"
    [[ -n "$data_dev" ]] && break
    sleep 1
  done
  [[ -n "$data_dev" ]] || die "Cannot map volume $vol_id to device via /dev/disk/by-id (timeout)"

  log "Data volume: $vol_id -> $data_dev"

  if ! blkid "$data_dev" >/dev/null 2>&1; then
    log "Formatting $data_dev as ext4..."
    mkfs.ext4 -F "$data_dev"
  fi

  local uuid
  uuid="$(blkid -s UUID -o value "$data_dev")"
  grep -q "$uuid" /etc/fstab || echo "UUID=$uuid $DATA_MOUNT ext4 defaults,nofail 0 2" >> /etc/fstab
  mount -a
}

install_maven() {
  local tool_root="$1"
  local maven_dir="$tool_root/apache-maven-$MAVEN_VERSION"
  mkdir -p "$tool_root"
  if [[ ! -x "$maven_dir/bin/mvn" ]]; then
    log "Installing Maven $MAVEN_VERSION..."
    curl -fsSL "https://archive.apache.org/dist/maven/maven-3/$MAVEN_VERSION/binaries/apache-maven-$MAVEN_VERSION-bin.tar.gz" \
      -o /tmp/apache-maven.tar.gz
    tar -xzf /tmp/apache-maven.tar.gz -C "$tool_root"
  fi
  mkdir -p /data/project/jenkins
  ln -sfn "$maven_dir" /data/project/jenkins/maven
}

install_oracle_jdk8u131() {
  local tool_root="$1"
  local java8_dir="$tool_root/jdk1.8.0_131"
  if [[ -x "$java8_dir/bin/java" ]]; then
    ln -sfn "$java8_dir" /usr/local/jdk8
    return 0
  fi
  log "Installing Oracle JDK $JAVA8_VERSION from S3..."
  aws s3api head-object --bucket "$S3_BUCKET" --key "$S3_PREFIX/jdk/jdk-8u131-linux-x64.tar.gz" >/dev/null 2>&1 \
    || die "Missing JDK tarball in S3: s3://$S3_BUCKET/$S3_PREFIX/jdk/jdk-8u131-linux-x64.tar.gz"
  aws s3 cp "s3://$S3_BUCKET/$S3_PREFIX/jdk/jdk-8u131-linux-x64.tar.gz" /tmp/jdk-8u131-linux-x64.tar.gz
  mkdir -p /tmp/jdk8u131
  tar -xzf /tmp/jdk-8u131-linux-x64.tar.gz -C /tmp/jdk8u131
  local found
  found="$(find /tmp/jdk8u131 -maxdepth 1 -type d -name 'jdk1.8.0_131' | head -n 1 || true)"
  [[ -n "$found" ]] || die "Cannot find extracted jdk1.8.0_131 under /tmp/jdk8u131"
  rm -rf "$java8_dir"
  mv "$found" "$java8_dir"
  rm -rf /tmp/jdk8u131
  ln -sfn "$java8_dir" /usr/local/jdk8
}

write_tools_profile() {
  cat >/etc/profile.d/jenkins-tools.sh <<'PROFILE'
export MAVEN_HOME=/data/project/jenkins/maven
export JAVA8_HOME=/usr/local/jdk8
export PATH="$JAVA8_HOME/bin:$MAVEN_HOME/bin:$PATH"
PROFILE
  chmod 0644 /etc/profile.d/jenkins-tools.sh
}

install_maven_settings_xml() {
  # Install Maven settings.xml from this repo into the instance.
  # - User level:   /home/jenkins/.m2/settings.xml
  # - Global level: /data/project/jenkins/maven/conf/settings.xml
  local jenkins_home_dir="/home/jenkins"
  local user_settings="$jenkins_home_dir/.m2/settings.xml"
  local global_settings="/data/project/jenkins/maven/conf/settings.xml"

  mkdir -p "$jenkins_home_dir/.m2"
  mkdir -p "$(dirname "$global_settings")"

  printf '%s' '${maven_settings_xml_b64}' | base64 -d >"$user_settings"
  [[ -s "$user_settings" ]] || die "Rendered Maven settings.xml is empty after base64 decode"
  grep -q "<settings" "$user_settings" || die "Rendered Maven settings.xml is invalid (missing <settings>)"

  # Keep the global settings identical to the user-level one
  cp -f "$user_settings" "$global_settings"

  chown -R jenkins:jenkins "$jenkins_home_dir/.m2" || true
  chown -R jenkins:jenkins /data/project/jenkins || true
  chmod 0644 "$user_settings" "$global_settings" || true

  log "Maven settings.xml installed: $user_settings and $global_settings"
}

install_maven_repository_cache() {
  # Pull pre-warmed Maven local repository from S3 and extract to /data/project/jenkins/Repository
  # Owner requirement: jenkins
  mkdir -p /data/project/jenkins
  if [[ -d "$MAVEN_REPO_DIR" ]] && [[ -n "$(ls -A "$MAVEN_REPO_DIR" 2>/dev/null || true)" ]]; then
    log "Maven Repository already exists, skip: $MAVEN_REPO_DIR"
    chown -R jenkins:jenkins /data/project/jenkins || true
    return 0
  fi

  log "Downloading Maven Repository cache from s3://$S3_BUCKET/$MAVEN_REPO_KEY ..."
  aws s3api head-object --bucket "$S3_BUCKET" --key "$MAVEN_REPO_KEY" >/dev/null 2>&1 \
    || die "Missing Maven Repository cache: s3://$S3_BUCKET/$MAVEN_REPO_KEY"

  local tar_path="/data/project/jenkins/Repository.tar.gz"
  aws s3 cp "s3://$S3_BUCKET/$MAVEN_REPO_KEY" "$tar_path"

  rm -rf "$MAVEN_REPO_DIR" || true
  tar -xzf "$tar_path" -C /data/project/jenkins

  # Handle nested tar layouts by locating Repository directory if not at expected path
  if [[ ! -d "$MAVEN_REPO_DIR" ]]; then
    local found=""
    found="$(find /data/project/jenkins -maxdepth 3 -type d -name Repository 2>/dev/null | head -n 1 || true)"
    [[ -n "$found" ]] || die "Repository dir not found after extracting $tar_path"
    [[ "$found" == "$MAVEN_REPO_DIR" ]] || { mkdir -p "$(dirname "$MAVEN_REPO_DIR")"; mv "$found" "$MAVEN_REPO_DIR"; }
  fi

  chown -R jenkins:jenkins /data/project/jenkins || true
  log "Maven Repository cache ready: $MAVEN_REPO_DIR"
}

install_jenkins_war() {
  mkdir -p /opt/jenkins
  log "Downloading Jenkins WAR $JENKINS_VERSION..."
  wget -O /opt/jenkins/jenkins.war "https://get.jenkins.io/war-stable/$JENKINS_VERSION/jenkins.war"
  chown jenkins:jenkins /opt/jenkins/jenkins.war || true
}

write_jenkins_env_file() {
  # Systemd EnvironmentFile for Jenkins controller process.
  # Jobs running on the controller (built-in node) can use these env vars directly.
  local env_file="/etc/default/jenkins-env"

  cat >"$env_file" <<'ENV'
# Managed by jenkins user-data.
# Format: KEY=VALUE (no "export").

ECR_BASE_URL=619071311647.dkr.ecr.ap-northeast-1.amazonaws.com
BACKEND_WEBHOOK_URL=https://open.larksuite.com/open-apis/bot/v2/hook/445bf114-3e73-496a-8887-a5deaf817b61
FRONTEND_WEBHOOK_URL=https://open.larksuite.com/open-apis/bot/v2/hook/445bf114-3e73-496a-8887-a5deaf817b61
S3_CAT=https://test.com/
ENV

  chmod 0644 "$env_file"
  chown root:root "$env_file" || true
  log "Jenkins env file written: $env_file"
}

write_systemd_unit() {
  cat > /etc/systemd/system/jenkins.service <<'SERVICE'
[Unit]
Description=Jenkins Server
After=network.target local-fs.target
RequiresMountsFor=/data/apps/jenkins/data

[Service]
Type=simple
User=jenkins
Group=jenkins
Environment="JENKINS_HOME=/data/apps/jenkins/data"
Environment="JAVA_OPTS=-Xmx1024m -Xms512m"
EnvironmentFile=-/etc/default/jenkins-env
ExecStart=/usr/bin/java -jar /opt/jenkins/jenkins.war --httpPort=8080
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
SERVICE
}

restore_jenkins_home() {
  local restore_dir="/tmp/jenkins-restore"
  mkdir -p "$restore_dir"
  systemctl daemon-reload
  systemctl stop jenkins || true

  log "Checking S3 restore artifacts..."
  aws sts get-caller-identity || log "[WARN] aws sts get-caller-identity failed (IAM profile not ready yet?)"

  aws s3api head-object --bucket "$S3_BUCKET" --key "$S3_PREFIX/jenkins_home.tar.gz" >/dev/null 2>&1 \
    || die "jenkins_home.tar.gz not found in s3://$S3_BUCKET/$S3_PREFIX/ (bootstrap requires full backup package)"

  log "Downloading jenkins_home.tar.gz..."
  aws s3 cp "s3://$S3_BUCKET/$S3_PREFIX/jenkins_home.tar.gz" "$restore_dir/jenkins_home.tar.gz"

  log "Restoring full Jenkins home (full replace)..."
  # Keep build tools directory if we install tools under $JENKINS_HOME/tools.
  # Otherwise the restore step would delete freshly installed tools and break /data/project/jenkins/maven symlink.
  mkdir -p "$JENKINS_HOME/tools"
  find "$JENKINS_HOME" -mindepth 1 -maxdepth 1 \
    ! -name "tools" \
    -exec rm -rf {} +
  tar -xzf "$restore_dir/jenkins_home.tar.gz" -C "$JENKINS_HOME"
  chown -R jenkins:jenkins "$JENKINS_HOME" || true
}

install_docker() {
  apt-get install -y docker.io
  systemctl enable docker
  systemctl start docker
  usermod -aG docker jenkins || true
}

install_clear_images_cron() {
  # docker image cleanup cron (root)
  # NOTE: cron minute field is 0-59, so "*/180 * * * *" is invalid; use every 3 hours instead.
  cat >/root/clear_images.sh <<'SH'
#!/usr/bin/env bash
set -euo pipefail

if ! command -v docker >/dev/null 2>&1; then
  exit 0
fi

# Best-effort: ensure docker is up before prune
systemctl start docker >/dev/null 2>&1 || true

docker system prune -a -f
SH
  chmod 0700 /root/clear_images.sh

  cat >/etc/cron.d/clear_images <<'CRON'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

0 */3 * * * root /bin/bash /root/clear_images.sh > /dev/null 2>&1
CRON
  chmod 0644 /etc/cron.d/clear_images

  systemctl enable cron >/dev/null 2>&1 || true
  systemctl restart cron >/dev/null 2>&1 || true
}

start_jenkins() {
  systemctl daemon-reload
  systemctl enable jenkins
  systemctl start jenkins
}

main() {
  setup_logging
  init_vars
  ensure_jenkins_user
  apt_bootstrap
  install_awscli
  mount_data_disk

  JENKINS_HOME="$DATA_MOUNT"
  mkdir -p "$JENKINS_HOME"
  chown -R jenkins:jenkins "$JENKINS_HOME" || true

  install_jenkins_war
  write_jenkins_env_file
  write_systemd_unit
  restore_jenkins_home

  # Build tools (persist on data disk, and should exist after restore)
  local tool_root="$JENKINS_HOME/tools"
  install_maven "$tool_root"
  install_oracle_jdk8u131 "$tool_root"
  write_tools_profile
  chown -R jenkins:jenkins "$tool_root" || true

  install_maven_repository_cache
  install_maven_settings_xml

  # Backup current state (best-effort)
  local ts
  ts="$(date +%F-%H%M%S)"
  tar -C "$JENKINS_HOME" -czf "/data/apps/jenkins/jenkins-backup-$ts.tar.gz" plugins jobs config.xml secrets users nodes >/dev/null 2>&1 || true

  start_jenkins
  install_docker
  install_clear_images_cron

  log "Jenkins initial admin password: $JENKINS_HOME/secrets/initialAdminPassword"
  log "user-data end"
}

main "$@"
