ARG BASE_IMAGE_REGISTRY=docker.io
ARG BASE_IMAGE=${BASE_IMAGE_REGISTRY}/centos:7

FROM ${BASE_IMAGE_REGISTRY}/ubuntu:22.04 as UBUNTU_ARM64
ENV CACERT_BUNDLE_VERSION=2026-10-20
ENV CACERT_BUNDLE_SHA256="796f1389bfea13c0ed78f663b765baaff54a508e5483786bd6ece73c5e3e3cbe"
RUN apt-get update && apt-get install -y wget
RUN wget https://curl.se/ca/cacert-${CACERT_BUNDLE_VERSION}.pem -O /cacert.pem
RUN echo "${CACERT_BUNDLE_SHA256}  /cacert.pem" | sha256sum --check

FROM --platform=linux/arm64 registry.ddbuild.io/agent-delivery/dd-pkg:v159349830-5b76aaad@sha256:8dbe9f8d9f386651bd6d29d0a0c56026ccdefccc42194109e711ae68d3ab00b5 AS dd_pkg

FROM --platform=linux/armhf ${BASE_IMAGE}

# Build Args
ARG GO_VERSION
ARG GO_SHA256_LINUX_ARMV6L
ARG DDA_VERSION
ARG DDA_NO_DYNAMIC_DEPS=1
ARG RUST_VERSION=1.91.0
ARG RUSTUP_VERSION=1.26.0
ARG RUSTUP_SHA256="f21c44b01678c645d8fbba1e55e4180a01ac5af2d38bcbd14aa665e0d96ed69a"
ARG RUSTUP_ARCH="armv7-unknown-linux-gnueabihf"
ARG DD_TARGET_ARCH=armhf
ARG RUBY_VERSION=2.7.2
ARG BUNDLER_VERSION=2.4.20
ARG GIT_VERSION=2.33.8
ARG GIT_SHA256="eafd10da9fdf86be0a79beb67c3537eead114f91836c685d5b9c969c961516ae"
ARG VAULT_VERSION=1.17.2
ARG VAULT_CHECKSUM=e8fa3d269cf90cdaa6e8b4c7e9172c45dce87d0a96f04b041016e9d97c7b9bdc
ARG VAULT_FILENAME="vault_${VAULT_VERSION}_linux_arm.zip"
ARG AWSCLI_VERSION=2.39.0
ARG AWSCLI_CHECKSUM="dde19bfed900623fa4779a2ff41d1e86961a3e2373e0f4e0538a85b7a78c6dea"
ARG CMAKE_VERSION=4.0.2
ARG CMAKE_CHECKSUM="1c3a82c8ca7cf12e0b17178f9d0c32f7ac773bd5651a98fcfd80fbf4977f8d48"
ARG ZSTD_VERSION=1.5.7
ARG ZSTD_SHA256="eb33e51f49a15e023950cd7825ca74a4a2b43db8354825ac24fc1b7ee09e6fa3"

# Environment
ENV PYTHONUTF8 1
ENV GOPATH /go
ENV GO_VERSION $GO_VERSION
ENV DD_TARGET_ARCH $DD_TARGET_ARCH
ENV BUNDLER_VERSION $BUNDLER_VERSION

# configure yum and rpm for running on non-armv7l architectures
RUN echo "armhfp" > /etc/yum/vars/basearch && \
    echo "armv7hl" > /etc/yum/vars/arch && \
    echo "armv7hl-redhat-linux-gnu" > /etc/rpm/platform && \
    mkdir -p /usr/local/etc/rpm && \
    echo "armv7hl-redhat-linux-gnu" > /usr/local/etc/rpm/platform

# Resolves a nasty NOKEY warning that appears when using yum
RUN rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-CentOS-7 && \
    rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-CentOS-SIG-AltArch-Arm32

# Centos 7 EOLed on July 1st, 2024. We need to switch to vault.centos.org to get the packages
RUN sed -i s/mirror.centos.org/vault.centos.org/g /etc/yum.repos.d/*.repo && \
    sed -i 's/^#.*baseurl=http/baseurl=http/g' /etc/yum.repos.d/*.repo && \
    sed -i 's/^mirrorlist=http/#mirrorlist=http/g' /etc/yum.repos.d/*.repo

# The last two lines contain dependencies for build of newer rpm
RUN yum -y install @development which perl-ExtUtils-MakeMaker ncurses-compat-libs git procps \
    curl-devel expat-devel gettext-devel openssl-devel systemd-devel zlib-devel bzip2 glibc-static tar pkgconfig  \
    libtool autoconf policycoreutils-python \
    bzip2-devel e2fsprogs-devel file-devel libacl-devel libarchive-devel libattr-devel \
    libxml2-devel lzo-devel nss nss-devel popt-devel sharutils xz-devel java \
    && yum clean all

# Build zstd from source (not available in CentOS 7 armhfp repos)
ADD --checksum=sha256:${ZSTD_SHA256} https://github.com/facebook/zstd/releases/download/v${ZSTD_VERSION}/zstd-${ZSTD_VERSION}.tar.gz /tmp/zstd-${ZSTD_VERSION}.tar.gz
RUN tar -xzf /tmp/zstd-${ZSTD_VERSION}.tar.gz -C /tmp \
    && cd /tmp/zstd-${ZSTD_VERSION} \
    && make -j$(nproc) \
    && make install \
    && cd / \
    && rm -rf /tmp/zstd-${ZSTD_VERSION} /tmp/zstd-${ZSTD_VERSION}.tar.gz

COPY --from=UBUNTU_ARM64 /cacert.pem /etc/pki/tls/certs/ca-bundle.crt

# Build new rpm
COPY patches/rpm-4.15.1-fix-rpmbuild-segfault.patch /tmp
# Cannot use HTTPS here: cert name is invalid
RUN curl -sL -o /tmp/rpm-4.15.1.tar.bz2 http://ftp.rpm.org/releases/rpm-4.15.x/rpm-4.15.1.tar.bz2 \
    && echo "ddef45f9601cd12042edfc9b6e37efcca32814e1e0f4bb8682d08144a3e2d230  /tmp/rpm-4.15.1.tar.bz2" | sha256sum --check \
    && cd /tmp \
    && tar -xjf /tmp/rpm-4.15.1.tar.bz2 \
    && cd rpm-4.15.1 \
    && cat /tmp/rpm-4.15.1-fix-rpmbuild-segfault.patch | patch -p1 \
    && ./configure --without-lua --without-audit \
    && make \
    && make install \
    && cd / \
    && rm -rf /tmp/rpm-4.15.1-fix-rpmbuild-segfault.patch /tmp/rpm-4.15.1.tar.bz2 /tmp/rpm-4.15.1

# Rebuild RPM database with the new rpm
RUN mkdir -p /usr/local/var/lib/rpm \
    && cp /var/lib/rpm/Packages /usr/local/var/lib/rpm/Packages \
    && /usr/local/bin/rpm --rebuilddb

# Git
RUN curl -OL "https://www.kernel.org/pub/software/scm/git/git-${GIT_VERSION}.tar.gz" \
    && echo "${GIT_SHA256}  git-${GIT_VERSION}.tar.gz" | sha256sum --check \
    # --no-same-owner: git tarball has a file with UID 110493 which makes pulling this image fail, because we use docker user namespacing and we can't have >65K UIDs. \
    && tar xzf "git-${GIT_VERSION}.tar.gz" --no-same-owner \
    && cd "git-${GIT_VERSION}" \
    && make -j$(nproc) all \
    && make prefix=/usr/local install \
    && cd .. \
    && rm -rf "git-${GIT_VERSION}" "git-${GIT_VERSION}.tar.gz"

RUN git config --global user.email "package@datadoghq.com" && \
    git config --global user.name "Bits"

# This trick preloads a dynamic library that will replace the uname syscall to pretend the machine is armv7l
# The fakearmv7l library gets installed in "/usr/local/lib/libfakearmv7l.so"
RUN git clone --depth 1 https://github.com/DataDog/fakearmv7l ; \
        cd fakearmv7l ; \
        make ; \
        make install ; \
        cd .. ; \
        rm -rf ./fakearmv7l ; \
        export LD_PRELOAD="/usr/local/lib/libfakearmv7l.so"

# Ruby
# Ruby's build dependencies
RUN yum -y install libyaml-devel libffi-devel readline-devel gdbm-devel ncurses-devel \
    && yum clean all
# The architecture goes in the compile flags, like `rvm install --with-arch` did: Ruby only
# understands a --with-arch configure option for Apple multi-architecture binaries and errors
# out with "unknown target architecture" for anything else. It has to go in Ruby's own cflags
# and cxxflags variables rather than in CFLAGS and CXXFLAGS, which would replace the default
# optimization, debug and warning flags. Ruby's LDFLAGS already expands CFLAGS, so the flag
# reaches link lines as well.
RUN --mount=type=bind,src=./setup/ruby.sh,dst=/mnt/ruby.sh \
    RUBY_VERSION=$RUBY_VERSION \
    RUBY_CONFIGURE_OPTS="--build=arm-linux-gnueabihf cflags=-march=armv7-a cxxflags=-march=armv7-a" \
    /mnt/ruby.sh
ENV PATH "/usr/local/ruby/bin:${PATH}"

# Rust is needed to compile the SDS library
RUN curl -sSL -o rustup-init https://static.rust-lang.org/rustup/archive/${RUSTUP_VERSION}/${RUSTUP_ARCH}/rustup-init \
    && echo "${RUSTUP_SHA256}  rustup-init" | sha256sum --check \
    && chmod +x ./rustup-init \
    && ./rustup-init -y --default-host=${RUSTUP_ARCH} --profile minimal --default-toolchain ${RUST_VERSION} \
    && echo "${RUSTUP_SHA256}  ${HOME}/.cargo/bin/rustc" | sha256sum --check \
    && rm ./rustup-init
ENV PATH "${HOME}/.cargo/bin:${PATH}"

# CONDA
ENV DDA_VERSION=$DDA_VERSION
ENV DDA_NO_DYNAMIC_DEPS=$DDA_NO_DYNAMIC_DEPS
RUN --mount=type=bind,src=./setup/python.sh,dst=/mnt/python.sh \
    --mount=type=bind,src=./python-packages-versions.txt,dst=/mnt/python-packages-versions.txt \
    /mnt/python.sh

# External calls configuration
COPY .awsconfig /root/.aws/config
COPY .curlrc .wgetrc /root/

# Install dd-pkg
COPY --from=dd_pkg /usr/local/bin/dd-pkg /usr/local/bin/dd-pkg

# Go
RUN curl -sL -o /tmp/golang.tar.gz https://go.dev/dl/go$GO_VERSION.linux-armv6l.tar.gz \
  && echo "$GO_SHA256_LINUX_ARMV6L  /tmp/golang.tar.gz" | sha256sum --check \
  && tar -C /usr/local -xzf /tmp/golang.tar.gz \
  && rm -f /tmp/golang.tar.gz
ENV PATH="/usr/local/go/bin:${PATH}"
ENV PATH="${GOPATH}/bin:${PATH}"

# Install & verify Bazelisk as Bazel bootstrapper
# 1. use Bazel for arm64 (matching kernel) with min sysroot (no Bazel for armv7l exists, fakearmv7l only spoofs `uname`)
# 2. also borrow C.utf8 (without it, Bazel's JVM defaults to US-ASCII, breaking Go tarball extraction on go1.25+)
RUN test ! -e /usr/lib/aarch64-linux-gnu && test ! -e /usr/lib/locale/C.utf8 && ln -s aarch64-linux-gnu/ld-linux-aarch64.so.1 /usr/lib/
COPY --from=UBUNTU_ARM64 /usr/lib/aarch64-linux-gnu/*.so.* /usr/lib/aarch64-linux-gnu/
COPY --from=UBUNTU_ARM64 /usr/lib/locale/C.utf8 /usr/lib/locale/C.utf8
RUN --mount=type=bind,src=./setup/bazelisk.sh,dst=/mnt/bazelisk.sh /mnt/bazelisk.sh

# Install vault: https://github.com/hashicorp/vault/blob/main/CHANGELOG.md https://releases.hashicorp.com/vault
RUN curl -LO https://releases.hashicorp.com/vault/${VAULT_VERSION}/${VAULT_FILENAME} && \
  echo "${VAULT_CHECKSUM} ${VAULT_FILENAME}" | sha256sum --check && \
  unzip -o ${VAULT_FILENAME} -d /usr/bin vault && \
  rm ${VAULT_FILENAME} && \
  # CMake for awscli
  curl --retry 10 -fsSLo cmake-${CMAKE_VERSION}.tar.gz https://github.com/Kitware/CMake/releases/download/v${CMAKE_VERSION}/cmake-${CMAKE_VERSION}.tar.gz && \
  echo "${CMAKE_CHECKSUM} cmake-${CMAKE_VERSION}.tar.gz" | sha256sum --check && \
  tar -xzf cmake-${CMAKE_VERSION}.tar.gz && \
  cd cmake-${CMAKE_VERSION} && \
  ./bootstrap && \
  make -j$(nproc) && \
  make install && \
  cd .. && \
  # AWS v2 cli
  curl --retry 10 -fsSLo awscli-${AWSCLI_VERSION}.tar.gz https://awscli.amazonaws.com/awscli-${AWSCLI_VERSION}.tar.gz && \
  echo "${AWSCLI_CHECKSUM} awscli-${AWSCLI_VERSION}.tar.gz" | sha256sum --check && \
  tar -xzf awscli-${AWSCLI_VERSION}.tar.gz && \
  cd awscli-${AWSCLI_VERSION} && \
  ./configure --with-download-deps && \
  make -j$(nproc) && \
  make install && \
  aws --version && \
  cd .. && \
  rm -rf awscli-${AWSCLI_VERSION} awscli-${AWSCLI_VERSION}.tar.gz

# Force umask to 0022
RUN echo "umask 0022" >> /root/.bashrc

# Entrypoint - only for local usage, Kubernetes-based Gitlab runners overwrite this
COPY entrypoint.sh /
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
