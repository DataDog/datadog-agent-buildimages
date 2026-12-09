#!/usr/bin/env bash

set -euo pipefail

source ./toolchains/scripts/lib.sh

# Publishing under main/ marks an artifact as canonical/trusted; publishing under
# branches/ keeps PR/feature-branch builds separate so they can never be picked up
# as if they were built from main.
if [[ "${CI_COMMIT_BRANCH:-}" == "${CI_DEFAULT_BRANCH:-}" ]]; then
    CHANNEL="main"
else
    CHANNEL="branches"
fi
KEY=$(toolchain_artifact_key "${TOOLCHAIN_HOST_ARCH}" "${TOOLCHAIN_TARGET_ARCH}" "${TOOLCHAIN_HASH}" "${CHANNEL}")
TRIPLET=$(toolchain_triplet "${TOOLCHAIN_TARGET_ARCH}")
ARCHIVE="${CI_PROJECT_DIR}/${TRIPLET}-gcc.tar.xz"

mass_upload() {
    local key="$1"
    local archive="$2"
    if OUTPUT=$(adms mass upload "${archive}" --path "${key%/*}/" 2>&1); then
        echo "${OUTPUT}"
    elif echo "${OUTPUT}" | grep -q "code = AlreadyExists"; then
        echo "Already published concurrently by another pipeline, nothing to do: ${key}"
    else
        echo "${OUTPUT}" >&2
        return 1
    fi
    echo "Published: https://mass-read.us1.ddbuild.io/internal/artifact/${key}"
}

# The licensed AIX sysroot ships as its own archive. Both stay on MASS
# (internal-only) instead of the public bucket below. The toolchain archive is
# what marks the recipe as published, so it's uploaded last.
if [[ "${TOOLCHAIN_TARGET_ARCH}" == "aix" ]]; then
    mass_upload "$(aix_sysroot_artifact_key "${KEY}")" "${CI_PROJECT_DIR}/${TRIPLET}-sysroot.tar.xz"
    mass_upload "${KEY}" "${ARCHIVE}"
    exit 0
fi

sha256sum "${ARCHIVE}" | awk '{print "sha256:" $1}' > "${ARCHIVE}.sha256"

# The bucket requires if-none-match on writes so artifacts can never be overwritten.
# A 412 here means another pipeline published this exact content-addressed artifact
# concurrently, which is fine: the recipe hash guarantees the content is the same.
upload() {
    local key="$1"
    local body="$2"
    if OUTPUT=$(aws s3api put-object --bucket dd-agent-build-artifacts --key "${key}" --body "${body}" --if-none-match '*' 2>&1); then
        echo "${OUTPUT}"
        return 0
    fi
    if echo "${OUTPUT}" | grep -q "PreconditionFailed"; then
        echo "Already published concurrently by another pipeline, nothing to do: ${key}"
        return 0
    fi
    echo "${OUTPUT}" >&2
    return 1
}

upload "${KEY}" "${ARCHIVE}"
upload "${KEY}.sha256" "${ARCHIVE}.sha256"

echo "Toolchain published: https://dd-agent-build-artifacts.s3.amazonaws.com/${KEY} ($(cat "${ARCHIVE}.sha256"))"
