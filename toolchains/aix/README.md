# AIX cross-compiler

`build-aix-cross.sh` builds a Linux-hosted GCC + binutils toolchain targeting
`powerpc-ibm-aix`. crosstool-ng doesn't support AIX, hence the dedicated script.

Versions and sources are pinned in `aix-version.env`. Changing any of the AIX
build inputs changes the toolchain hash, so CI rebuilds and publishes a new
artifact to MASS.

## Forks

Upstream GCC and binutils need fixes to build working AIX binaries. Those
fixes live in forks, in branches that are also used to upstream them:

- GCC: https://github.com/chouquette/gcc
  - `chouquette/datadog-patchset-gcc-13`: on top of GCC 13, matching the
    libstdc++ shipped by IBM's AIX Toolbox. This is what we build.
  - `chouquette/datadog-patchset-last-stable`: on top of the latest release.
  - `chouquette/datadog-patchset`: on top of upstream `master`.
- binutils: https://github.com/chouquette/binutils-gdb
  - `chouquette/datadog-patchset-last-stable`: on top of the latest release.
    This is what we build.
  - `chouquette/datadog-patchset`: on top of upstream `master`.

Each fix also gets a dedicated branch on top of upstream `master`, to send it
upstream.

The build pins commits from those branches.

## Updating

1. Rebase the relevant fork branch on the new upstream baseline and fix
   conflicts.
2. Update the matching `*_GIT_COMMIT` in `aix-version.env`.

## Sysroot

The AIX headers and libraries are proprietary and can't be downloaded. The
sysroot is stored on MASS (`AIX_SYSROOT_URL`). See the end of
`build-aix-cross.sh` for how to harvest a new sysroot from an AIX machine.

The build publishes two archives, both to MASS only:

- `<triplet>-gcc.tar.xz`: the toolchain, without any AIX content.
- `<triplet>-sysroot.tar.xz`: the sysroot, at `compiler/<triplet>/sysroot`.

GCC and binutils find the sysroot relative to their own location, so no
`--sysroot` flag is needed. To use the toolchain:

1. Extract both archives in the same directory.
2. Run `compiler/libexec/gcc/<triplet>/<gcc version>/install-tools/mkheaders <absolute path to compiler>`.
   This generates GCC's `include-fixed` headers from the sysroot. They're
   derived from the AIX headers, so they aren't shipped with the toolchain.

`toolchains/scripts/fetch-toolchain.sh` does both.
