#!/bin/bash
# =============================================================================
# backend_setup.sh — runs on first boot of the backend EC2 instance.
# Installs Docker, the Docker Compose v2 plugin, and git so the MuchToDo
# stack can be built and run with `docker compose up -d --build`.
# =============================================================================
set -euxo pipefail

COMPOSE_VERSION="v2.32.4"

# --- Swap (t3.micro has 1 GiB RAM; building the Go image in place can OOM) ---
if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=2048
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# --- System packages ---
yum update -y
yum install -y git

# --- Docker (Amazon Linux 2 extras) ---
amazon-linux-extras install -y docker
systemctl enable docker
systemctl start docker

# Allow ec2-user to run docker without sudo (takes effect on next login)
usermod -aG docker ec2-user

# --- Docker Compose v2 (as a CLI plugin: `docker compose`) ---
mkdir -p /usr/local/lib/docker/cli-plugins
curl -SL "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# Also expose the legacy `docker-compose` command for convenience
ln -sf /usr/local/lib/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose

# --- Sanity log ---
docker --version            >> /var/log/backend_setup.log 2>&1
docker compose version      >> /var/log/backend_setup.log 2>&1
echo "backend_setup.sh complete" >> /var/log/backend_setup.log
