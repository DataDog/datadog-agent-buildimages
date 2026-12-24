#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail

# `pass` recommends `xdg-utils`, which pulls in x11-utils, the whole Mesa/Vulkan
# stack and a second LLVM (`libllvm20` exists only for `mesa-libgallium` and
# `mesa-vulkan-drivers`) for about 300 MB of GPU drivers in a build image.
# Install without recommends and name the ones that are actually useful:
# `xclip` and `wl-clipboard` back `pass -c`, `qrencode` backs `pass show -q`
# and `tree` is used by `pass` to list the store.
apt-get update && apt-get install -y --no-install-recommends \
    pass \
    qrencode \
    tree \
    wl-clipboard \
    xclip

# Must happen in the same layer as the installation to make the image smaller
apt-get clean && rm -rf /var/lib/apt/lists/*
