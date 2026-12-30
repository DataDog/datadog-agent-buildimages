#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail

# The AWS CLI needs groff to render its help text.
apt-get update && apt-get install -y --no-install-recommends groff-base

# Must happen in the same layer as the installation to make the image smaller
apt-get clean && rm -rf /var/lib/apt/lists/*
