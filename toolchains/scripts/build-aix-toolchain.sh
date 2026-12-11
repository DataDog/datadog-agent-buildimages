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
# ships with the sysroot rather than the toolchain. Check that mkheaders
# regenerates it identically, so consumers can still run it. mkheaders.conf
# records the sysroot headers as an absolute build path; make it relative to
# the prefix given to mkheaders.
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
"${MKHEADERS}" "${PREFIX}"
diff -r -x README "${WORKDIR}/include-fixed-build" "${INCLUDE_FIXED}"

# fixincl records the absolute path of the original headers in comments.
find "${INCLUDE_FIXED}" -type f -exec sed -i "s|${PREFIX}/||g" {} +
if grep -rlF "${PREFIX}" "${INCLUDE_FIXED}"; then
    echo "Build prefix left in the files above" >&2
    exit 1
fi

# The sysroot and include-fixed are proprietary, so they are split from the
# toolchain into their own archive. It extracts to the same layout, so
# consumers extract both archives in the same directory.
SYSROOT_PACKAGE_DIR="${WORKDIR}/sysroot-package"
SYSROOT_INCLUDE_FIXED="${SYSROOT_PACKAGE_DIR}/compiler/lib/gcc/${TRIPLET}/${GCC_VERSION}/include-fixed"
mkdir -p "${SYSROOT_PACKAGE_DIR}/compiler/${TRIPLET}" "${SYSROOT_INCLUDE_FIXED}"
mv "${SYSROOT_DIR}" "${SYSROOT_PACKAGE_DIR}/compiler/${TRIPLET}/sysroot"
find "${INCLUDE_FIXED}" -mindepth 1 -maxdepth 1 ! -name README -exec mv -t "${SYSROOT_INCLUDE_FIXED}" {} +

tar cJf "${CI_PROJECT_DIR}/${TRIPLET}-gcc.tar.xz" -C "${WORKDIR}" compiler
tar cJf "${CI_PROJECT_DIR}/${TRIPLET}-sysroot.tar.xz" -C "${SYSROOT_PACKAGE_DIR}" compiler
