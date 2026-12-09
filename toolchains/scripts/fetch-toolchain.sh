#!/usr/bin/env bash

set -euo pipefail
# Exit code 3 is reserved for download failures, so callers can tell them apart.
trap 'exit 1' ERR

source ./toolchains/scripts/lib.sh

HOST_ARCH="$1"
TARGET_ARCH="$2"
DEST="$3"

HASH=$(resolve_toolchain_hash "${HOST_ARCH}" "${TARGET_ARCH}")
CHANNEL=$(resolve_toolchain_channel "${HOST_ARCH}" "${TARGET_ARCH}" "${HASH}")
if [[ -z "${CHANNEL}" ]]; then
    echo "No published toolchain for host=${HOST_ARCH} target=${TARGET_ARCH} (hash=${HASH})" >&2
    exit 3
fi
KEY=$(toolchain_artifact_key "${HOST_ARCH}" "${TARGET_ARCH}" "${HASH}" "${CHANNEL}")
TARBALL=$(mktemp)

mass_fetch() {
    local key="$1"
    local out="$2"
    local checksum_sri actual_sri
    checksum_sri=$(curl --retry 10 -sSf "https://mass-read.us1.ddbuild.io/internal/v1/api/artifact/${key}" | grep -o '"checksum_sri":"[^"]*"' | cut -d'"' -f4) || return 3
    curl --retry 10 -sSfL "https://mass-read.us1.ddbuild.io/internal/artifact/${key}" -o "${out}" || return 3
    actual_sri="sha256-$(openssl dgst -sha256 -binary "${out}" | openssl base64 -A)"
    [[ "${actual_sri}" == "${checksum_sri}" ]] || { echo "Checksum mismatch for ${key}: expected ${checksum_sri}, got ${actual_sri}" >&2; return 1; }
}

if [[ "${TARGET_ARCH}" == "aix" ]]; then
    SYSROOT_TARBALL=$(mktemp)
    mass_fetch "${KEY}" "${TARBALL}" || exit
    mass_fetch "$(aix_sysroot_artifact_key "${KEY}")" "${SYSROOT_TARBALL}" || exit

    mkdir -p "${DEST}"
    tar xf "${TARBALL}" -C "${DEST}"
    tar xf "${SYSROOT_TARBALL}" -C "${DEST}"
    rm "${TARBALL}" "${SYSROOT_TARBALL}"

    # include-fixed isn't shipped since it's derived from the sysroot headers.
    COMPILER_DIR=$(cd "${DEST}/compiler" && pwd -P)
    MKHEADERS=$(find "${COMPILER_DIR}/libexec/gcc" -path '*/install-tools/mkheaders' -print -quit)
    [[ -n "${MKHEADERS}" ]] || { echo "mkheaders not found in ${COMPILER_DIR}" >&2; exit 1; }
    "${MKHEADERS}" "${COMPILER_DIR}"

    # Go's linker looks up the AIX startup files this way, without --sysroot.
    CRT0=$("${COMPILER_DIR}/bin/$(toolchain_triplet aix)-gcc" -maix64 -print-file-name=crt0_64.o)
    [[ "${CRT0}" == "${COMPILER_DIR}"/* && -f "${CRT0}" ]] || { echo "crt0_64.o not found in the sysroot: ${CRT0}" >&2; exit 1; }
    exit 0
fi

S3_BASE_URL="https://dd-agent-build-artifacts.s3.amazonaws.com"
CHECKSUM=$(curl --retry 10 -sSf "${S3_BASE_URL}/${KEY}.sha256")
CHECKSUM="${CHECKSUM#sha256:}"
curl --retry 10 -sSf "${S3_BASE_URL}/${KEY}" -o "${TARBALL}"
echo "${CHECKSUM}  ${TARBALL}" | sha256sum -c -

mkdir -p "${DEST}"
tar xf "${TARBALL}" -C "${DEST}"
rm "${TARBALL}"
