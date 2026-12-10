#!/usr/bin/env bash

set -euo pipefail

source "${CI_PROJECT_DIR}/toolchains/scripts/lib.sh"
source "${CI_PROJECT_DIR}/toolchains/aix/aix-version.env"

TRIPLET=$(toolchain_triplet aix)

WORKDIR=$(mktemp -d)
echo "Building AIX cross-compiler in ${WORKDIR}"

SYSROOT_TARBALL="${WORKDIR}/aix-sysroot.tar.gz"
curl --retry 10 -fL "${AIX_SYSROOT_URL}" -o "${SYSROOT_TARBALL}"
echo "${AIX_SYSROOT_SHA256}  ${SYSROOT_TARBALL}" | sha256sum -c -

SYSROOT_EXTRACTED="${WORKDIR}/sysroot-extracted"
mkdir -p "${SYSROOT_EXTRACTED}"
tar -xf "${SYSROOT_TARBALL}" -C "${SYSROOT_EXTRACTED}"

SYSROOT_INC=$(find "${SYSROOT_EXTRACTED}" -type d -path '*/usr/include' -print -quit)
[[ -n "${SYSROOT_INC}" ]] || { echo "Could not locate usr/include in the downloaded AIX sysroot" >&2; exit 1; }

# GCC and binutils only resolve the sysroot relative to their own location when
# it is configured under the prefix, so place it there before building.
PREFIX="${WORKDIR}/compiler"
SYSROOT_DIR="${PREFIX}/${TRIPLET}/sysroot"
mkdir -p "${PREFIX}/${TRIPLET}"
mv "$(cd "${SYSROOT_INC}/../.." && pwd)" "${SYSROOT_DIR}"

BINUTILS_GIT_URL="${BINUTILS_GIT_URL}" GCC_GIT_URL="${GCC_GIT_URL}" \
"${CI_PROJECT_DIR}/toolchains/aix/build-aix-cross.sh" \
    --sysroot "${SYSROOT_DIR}" \
    --prefix "${PREFIX}" \
    --aix-version "${AIX_VERSION}" \
    --binutils-commit "${BINUTILS_GIT_COMMIT}" \
    --gcc-commit "${GCC_GIT_COMMIT}"

# include-fixed holds copies of the AIX headers patched by fixincludes, so it
# can't ship with the toolchain. Consumers regenerate it with mkheaders once
# the sysroot is in place. mkheaders.conf records the sysroot headers as an
# absolute build path; make it relative to the prefix given to mkheaders.
GCC_VERSION=$("${PREFIX}/bin/${TRIPLET}-gcc" -dumpversion)
INCLUDE_FIXED="${PREFIX}/lib/gcc/${TRIPLET}/${GCC_VERSION}/include-fixed"
MKHEADERS="${PREFIX}/libexec/gcc/${TRIPLET}/${GCC_VERSION}/install-tools/mkheaders"
MKHEADERS_CONF="${PREFIX}/lib/gcc/${TRIPLET}/${GCC_VERSION}/install-tools/mkheaders.conf"

sed -i "s|${PREFIX}/|\${prefix}/|g" "${MKHEADERS_CONF}"
if grep -qF "${PREFIX}" "${MKHEADERS_CONF}"; then
    echo "Build prefix left in ${MKHEADERS_CONF}:" >&2
    cat "${MKHEADERS_CONF}" >&2
    exit 1
fi

cp -a "${INCLUDE_FIXED}" "${WORKDIR}/include-fixed-build"
CONFIG_SHELL=/bin/sh "${MKHEADERS}" "${PREFIX}"
diff -r -x README "${WORKDIR}/include-fixed-build" "${INCLUDE_FIXED}"

# The sysroot and include-fixed are proprietary, so they are split from the
# toolchain into their own archive. It extracts to the same layout, so
# consumers extract both archives in the same directory, then run mkheaders.
SYSROOT_PACKAGE_DIR="${WORKDIR}/sysroot-package"
mkdir -p "${SYSROOT_PACKAGE_DIR}/compiler/${TRIPLET}"
mv "${SYSROOT_DIR}" "${SYSROOT_PACKAGE_DIR}/compiler/${TRIPLET}/sysroot"
find "${INCLUDE_FIXED}" -mindepth 1 -delete

tar cJf "${CI_PROJECT_DIR}/${TRIPLET}-gcc.tar.xz" -C "${WORKDIR}" compiler
tar cJf "${CI_PROJECT_DIR}/${TRIPLET}-sysroot.tar.xz" -C "${SYSROOT_PACKAGE_DIR}" compiler

mkdir -p "${WORKDIR}/verify"
VERIFY_DIR=$(cd "${WORKDIR}/verify" && pwd -P)
tar xf "${CI_PROJECT_DIR}/${TRIPLET}-gcc.tar.xz" -C "${VERIFY_DIR}"
tar xf "${CI_PROJECT_DIR}/${TRIPLET}-sysroot.tar.xz" -C "${VERIFY_DIR}"
CONFIG_SHELL=/bin/sh "${VERIFY_DIR}/compiler/libexec/gcc/${TRIPLET}/${GCC_VERSION}/install-tools/mkheaders" "${VERIFY_DIR}/compiler"

# Go's linker looks up the AIX startup files this way, without --sysroot.
CRT0=$("${VERIFY_DIR}/compiler/bin/${TRIPLET}-gcc" -maix64 -print-file-name=crt0_64.o)
[[ "${CRT0}" == "${VERIFY_DIR}/compiler/"* && -f "${CRT0}" ]] || { echo "crt0_64.o not found in the sysroot: ${CRT0}" >&2; exit 1; }
