# The gitlab-agent-deploy image is used in our Gitlab deploy and promotion pipelines.

# NOTE: this image is used:
# - in the agent-release-management repository, to promote A5/A6/A7 packages to prod
# - in the datadog-agent repository, to promote A6/A7 packages to staging
# - ["soon" as of 2020-09-29] in the mars-jenkins-scripts repository, to promote A5 packages to staging
# When updating the gitlab-agent-deploy image, don't forget to update these three repos
# and test that promotion jobs work as expected with the new image.

# This is a workaround since `--from` does not support variable interpolation, but declaring a stage and using it as a source for the next stage does
# See https://forums.docker.com/t/how-can-i-expand-a-variable-within-a-copy-command-in-the-dockerfile/113538/7

ARG BASE_IMAGE_REGISTRY=registry.ddbuild.io/images/mirror
ARG DATADOG_PACKAGES_VERSION=42796a26609b975947ddaafe1672dd04f47418ea
FROM registry.ddbuild.io/ci/datadog-packages/artifact:${DATADOG_PACKAGES_VERSION} AS datadog_packages

FROM registry.ddbuild.io/agent-delivery/dd-pkg:v159349830-5b76aaad@sha256:8dbe9f8d9f386651bd6d29d0a0c56026ccdefccc42194109e711ae68d3ab00b5 AS dd_pkg

FROM ${BASE_IMAGE_REGISTRY}/ubuntu:18.04

ARG RUBY_VERSION_ARG=2.7.8
ARG BUNDLER_VERSION_ARG=2.5.21
ARG RPM_S3_VERSION_ARG=0.8.0
ARG GO_VERSION
ARG GO_SHA256_LINUX_AMD64
ARG DDA_VERSION
ARG DDA_NO_DYNAMIC_DEPS
ARG DATADOG_CI_SHA=6bfead2585e062a4db0fb6f58cc8c34c26f3333e02e68931e18aeaacf141efdb
ARG DATADOG_CI_VERSION=5.26.1
ARG PYTHON_VERSION=3.12.6
ARG VAULT_VERSION=1.17.2
ARG VAULT_CHECKSUM=a0c0449e640c8be5dcf7b7b093d5884f6a85406dbb86bbad0ea06becad5aaab8
ARG VAULT_FILENAME="vault_${VAULT_VERSION}_linux_amd64.zip"
ARG AWSCLI_VERSION=2.39.0
ARG AWSCLI_CHECKSUM=6c89ce7ed7bc0a2520e2bc3eeedfea4e2eb2e7da2836860c9471871408404036

ENV RUBY_VERSION=$RUBY_VERSION_ARG \
    BUNDLER_VERSION=$BUNDLER_VERSION_ARG \
    RPM_S3_VERSION=$RPM_S3_VERSION_ARG \
    PYTHONUTF8=1 \
    DDA_NO_DYNAMIC_DEPS=$DDA_NO_DYNAMIC_DEPS \
    DATADOG_PACKAGES_VERSION=$DATADOG_PACKAGES_VERSION

# Remove the early return on non-interactive shells, which makes sourcing the file not activate conda
RUN grep -v return /root/.bashrc >> /root/newbashrc && cp /root/newbashrc /root/.bashrc
# Install git from PPA to install latest version of git that is not available in Ubuntu 18.04 repos
RUN apt-get update && apt-get install -y software-properties-common \
    && add-apt-repository -y ppa:git-core/ppa

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y \
    build-essential \
    createrepo \
    curl \
    git \
    gnupg1 \
    libffi-dev \
    libgdbm-dev \
    libgmp-dev \
    libssl-dev \
    libyaml-dev \
    procps \
    python-boto \
    python-deltarpm \
    python2.7-dev \
    shellcheck \
    make  \
    zlib1g-dev  \
    libbz2-dev  \
    libreadline-dev  \
    libsqlite3-dev  \
    wget  \
    llvm  \
    libncurses5-dev  \
    xz-utils  \
    tk-dev  \
    libxml2-dev  \
    libxmlsec1-dev  \
    libffi-dev  \
    liblzma-dev \
    unzip \
    zstd \
    ca-certificates \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
    && chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" > /etc/apt/sources.list.d/github-cli.list \
    && apt update \
    && apt install gh -y \
    && curl -fsSL https://github.com/DataDog/datadog-ci/releases/download/v${DATADOG_CI_VERSION}/datadog-ci_linux-x64 --output "/usr/local/bin/datadog-ci" \
    && echo "${DATADOG_CI_SHA} /usr/local/bin/datadog-ci" | sha256sum --check \
    && chmod +x /usr/local/bin/datadog-ci \
    # AWS v2 cli
    && curl --retry 10 -fsSLo awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64-${AWSCLI_VERSION}.zip \
    && echo "${AWSCLI_CHECKSUM} awscliv2.zip" | sha256sum --check \
    && unzip -q awscliv2.zip \
    && ./aws/install \
    && rm -rf aws awscliv2.zip \
    && rm -rf /var/lib/apt/lists/*

# Use gnupg1 instead of gnupg2, our scripts and rpm-s3 are currently not compatible with gnupg2
RUN mv /usr/bin/gpg /usr/bin/gpg2 && ln -s /usr/bin/gpg1 /usr/bin/gpg

# Python 2 deps
RUN curl https://bootstrap.pypa.io/pip/2.7/get-pip.py -o get-pip.py \
    && python2 get-pip.py

RUN python2 -m pip install \
    boto3==1.14.7 \
    pexpect==3.2

# Python install
ENV PYENV_ROOT="/.pyenv"
ENV PATH="$PYENV_ROOT/shims:$PYENV_ROOT/bin:$PATH"

RUN git clone --depth=1 https://github.com/pyenv/pyenv.git ${PYENV_ROOT} && \
    pyenv install ${PYTHON_VERSION} && \
    pyenv global ${PYTHON_VERSION}

# Python 3 deps
RUN --mount=type=bind,src=./python-packages-versions.txt,dst=/mnt/python-packages-versions.txt \
    . /mnt/python-packages-versions.txt \
    && pip3 install pip==${DD_PIP_VERSION_PY3} \
    && pip3 install "git+https://github.com/DataDog/datadog-agent-dev.git@${DDA_VERSION}" \
    && dda -v self dep sync -f legacy-build -f legacy-agent-deploy \
    && pyenv rehash

# External calls configuration
COPY .awsconfig /root/.aws/config
COPY .curlrc .wgetrc /root/

# Setup git credentials so we can create commits
RUN git config --global user.email "package@datadoghq.com" && \
    git config --global user.name "Bits"

# Install Mono
RUN gpg --no-default-keyring --keyring /usr/share/keyrings/mono-official-archive-keyring.gpg --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys 3FA7E0328081BFF6A14DA29AA6A19B38D3D831EF \
    && echo "deb [signed-by=/usr/share/keyrings/mono-official-archive-keyring.gpg] https://download.mono-project.com/repo/ubuntu stable-bionic main" | tee /etc/apt/sources.list.d/mono-official-stable.list \
    && chmod 644 /usr/share/keyrings/mono-official-archive-keyring.gpg \
    && apt update \
    && apt install -y mono-devel

# Install .NET
RUN UBUNTU_VERSION=$(cat /etc/os-release | grep VERSION_ID | cut -d = -f 2 | xargs) && \
    wget https://packages.microsoft.com/config/ubuntu/${UBUNTU_VERSION}/packages-microsoft-prod.deb -O packages-microsoft-prod.deb \
    && dpkg -i packages-microsoft-prod.deb \
    && rm packages-microsoft-prod.deb \
    && apt update \
    && apt install -y dotnet-sdk-6.0

# Install Chocolatey - can't use native ADD because the build requires a full clone (relies on GitVersion)
RUN git clone https://github.com/chocolatey/choco.git \
    && cd choco \
    && git checkout 4321c87bceeaf7f6262d2616f20bddd7e432e8d8 \
    && ./build.sh \
    && cp -r ./code_drop/temp/_PublishedApps/choco /opt/chocolatey \
    && cp ./docker/choco_wrapper /usr/local/bin/choco \
    && rm -rf /choco

ENV ChocolateyInstall=/opt/chocolatey

# Ruby
COPY ./agent-deploy/Gemfile ./agent-deploy/Gemfile.lock ./

# BUNDLER_VERSION is overridden here because Gemfile.lock was bundled with 1.17.3
RUN --mount=type=bind,src=./setup/ruby.sh,dst=/mnt/ruby.sh BUNDLER_VERSION=1.17.3 /mnt/ruby.sh
ENV PATH="/usr/local/ruby/bin:${PATH}"
RUN bundle install

# s3cmd
RUN cd opt && curl -sSL https://downloads.sourceforge.net/project/s3tools/s3cmd/1.5.2/s3cmd-1.5.2.tar.gz > s3cmd-1.5.2.tar.gz && \
    tar -xzvf s3cmd-1.5.2.tar.gz && \
    ln -s `pwd`/s3cmd-1.5.2/s3cmd /usr/bin/s3cmd

# rpm-s3
RUN git clone --depth 1 --branch $RPM_S3_VERSION https://github.com/DataDog/rpm-s3 /opt/rpm-s3
RUN printf '#!/bin/bash\nexec /opt/rpm-s3/bin/rpm-s3 $@' > /usr/local/bin/rpm-s3
RUN chmod +x /usr/local/bin/rpm-s3

# jq
RUN curl -fsSL https://github.com/stedolan/jq/releases/download/jq-1.5/jq-linux64 -o /usr/local/bin/jq && \
    chmod +x /usr/local/bin/jq

# golang
RUN curl -LO https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz && \
    echo "${GO_SHA256_LINUX_AMD64}  go${GO_VERSION}.linux-amd64.tar.gz" | sha256sum --check && \
    tar -C /usr/local -xzf go${GO_VERSION}.linux-amd64.tar.gz && \
    rm -f go${GO_VERSION}.linux-amd64.tar.gz
ENV GOPATH /go
ENV GO_VERSION $GO_VERSION
ENV PATH="$PATH:/usr/local/go/bin"
ENV PATH="${GOPATH}/bin:${PATH}"

# Install & verify Bazelisk as Bazel bootstrapper
RUN --mount=type=bind,src=./setup/bazelisk.sh,dst=/mnt/bazelisk.sh /mnt/bazelisk.sh

# Install vault: https://github.com/hashicorp/vault/blob/main/CHANGELOG.md https://releases.hashicorp.com/vault
RUN curl -LO https://releases.hashicorp.com/vault/${VAULT_VERSION}/${VAULT_FILENAME} && \
  echo "${VAULT_CHECKSUM} ${VAULT_FILENAME}" | sha256sum --check && \
  unzip -o ${VAULT_FILENAME} -d /usr/bin vault && \
  rm ${VAULT_FILENAME}

# Install authanywhere for infra token management
ADD --checksum=sha256:05d14b25e4607cc9e14867f2a0f38774869ae609eec890168e57de9a1b428e37 "https://binaries.ddbuild.io/dd-source/authanywhere/v0.0.2/authanywhere-tar.tar.gz" /tmp/authanywhere/authanywhere-tar.tar.gz
RUN --mount=type=bind,src=./setup/authanywhere.sh,dst=/mnt/authanywhere.sh /mnt/authanywhere.sh && rm -rf /tmp/authanywhere

# Add the deploy scripts
COPY ./agent-deploy/deploy-scripts /deploy_scripts
RUN chmod +x /deploy_scripts/check_apt_pool.sh
RUN chmod +x /deploy_scripts/fail_deb_is_pkg_already_exists.sh
RUN /bin/bash -l -c "cd /deploy_scripts/cloudfront-invalidation && \
    bundle install"

# Install datadog-package
COPY --from=datadog_packages /datadog-package /go/bin/datadog-package

# Install dd-pkg
COPY --from=dd_pkg /usr/local/bin/dd-pkg /usr/local/bin/dd-pkg

# Install dd-octo-sts
COPY --from=registry.ddbuild.io/dd-octo-sts:v1.9.3@sha256:f8412df42db2e1879182c820ea4ef600ab4375c5b696a24151c7f0dd931ffee6 /usr/local/bin/dd-octo-sts /usr/local/bin/dd-octo-sts

# Install ddsign
COPY --from=registry.ddbuild.io/ddsign:v1.11.26@sha256:d45c5924b2dbdca23d18d8822fe06ddc34afdb9d4e703df5225fbaea43ddb04b /usr/local/bin/ddsign /usr/local/bin/ddsign
RUN ddsign --version

# Install Datadog private CA certificates
# (to be able to use services via Fabric)
COPY --from=registry.ddbuild.io/images/datadog-ca-certs:standard /certs/ /usr/local/share/ca-certificates/
# Ubuntu 18.04's ca-certificates still ships untrusted emSign/eMudhra roots and won't be updated - manually blacklist (#incident-62343).
RUN chmod -R o-w /usr/local/share/ca-certificates \
    && sed -i -E 's#^(mozilla/(emSign_(ECC_Root_CA_-_G3|ECC_Root_CA_-_C3|Root_CA_-_C1)|Comodo_AAA_Services_root)\.crt)$#!\1#' /etc/ca-certificates.conf \
    && update-ca-certificates --fresh \
    && ! ls /etc/ssl/certs | grep -qE '^(emSign_(ECC_Root_CA_-_G3|ECC_Root_CA_-_C3|Root_CA_-_C1)|Comodo_AAA_Services_root)\.pem$'
# botocore otherwise verifies against certifi or its own vendored bundle, which still trust those roots (Python 2 boto3 can't be updated).
ENV AWS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt

# Entrypoint
COPY ./agent-deploy/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
