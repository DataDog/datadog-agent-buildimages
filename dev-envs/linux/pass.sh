#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail

apt-get update && apt-get install -y pass

# Must happen in the same layer as the installation to make the image smaller
apt-get clean && rm -rf /var/lib/apt/lists/*
