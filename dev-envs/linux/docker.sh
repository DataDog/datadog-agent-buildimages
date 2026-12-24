#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail

# https://docs.docker.com/engine/install/ubuntu/
apt-get update
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" | \
  tee /etc/apt/sources.list.d/docker.list > /dev/null

apt-get update
# Only the client is installed: dev envs talk to the host daemon through the
# /var/run/docker.sock bind mount wired up by init/entrypoint.sh. The engine
# (docker-ce) and containerd.io add about 190 MB for a daemon nothing starts.
apt-get install -y --no-install-recommends docker-ce-cli docker-buildx-plugin docker-compose-plugin

# Must happen in the same layer as the installation to make the image smaller
apt-get clean && rm -rf /var/lib/apt/lists/*
