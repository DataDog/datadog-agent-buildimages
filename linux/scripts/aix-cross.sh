#!/usr/bin/env bash

set -euxo pipefail

# /opt/aix-cross must exist even when not populated below: the final image
# stage COPYs it unconditionally. It won't be populated if fetching the
# toolchain was skipped or failed (see the aix_cross_builder stage).
mkdir -p /opt/aix-cross

if [ ! -d /opt/aix-cross/compiler/bin ]; then
    exit 0
fi

# The compiler finds its sysroot relative to its own location, so the tools
# are only symlinked.
mkdir -p /opt/aix-cross/bin
for tool in /opt/aix-cross/compiler/bin/powerpc-ibm-aix*; do
    ln -s "$tool" "/opt/aix-cross/bin/$(basename "$tool")"
done

# Kept for users still passing --sysroot=/opt/aix-cross/sysroot.
sysroot=(/opt/aix-cross/compiler/powerpc-ibm-aix*/sysroot)
ln -s "${sysroot[0]#/opt/aix-cross/}" /opt/aix-cross/sysroot
