ARG BASE_IMAGE=datadog/agent-buildimages-linux
ARG BASE_IMAGE_TAG=latest

FROM ${BASE_IMAGE}:${BASE_IMAGE_TAG} AS base

ARG DDA_VERSION=""

# Ensure all setup runs as root, even though the base build image now defaults
# to a non-root user. The entrypoint will later drop to a host-mapped UID/GID
# for developers.
# hadolint global ignore=DL3002
USER root

ENV LC_ALL=C.UTF-8
ENV LANG=C.UTF-8

# Set up HOME during the image build. The entrypoint assigns it to the
# runtime target user before startup creates user state.
ARG HOME=/home/dd
ENV PATH="${HOME}/.local/bin:${PATH}"
RUN mkdir -p "${HOME}" && \
    chgrp build-shared "${HOME}" && \
    chmod g+rwxs,o+rx "${HOME}"

# We set up shells first so that config can be modified as part of subsequent steps.
# Shells require scripts to set environment variables and add to PATH. These same
# scripts require the shells to be set up, leaving us with a cyclical dependency.
# To break this cycle:
# hadolint global ignore=DL3059
# 1. Set up shells using only workspace-mounted scripts to update environment variables, (no ~/.scripts yet)
RUN --mount=type=bind,src=./zsh.sh,dst=/mnt/zsh.sh /mnt/zsh.sh
RUN --mount=type=bind,src=./nushell.sh,dst=/mnt/nushell.sh \
    --mount=type=bind,src=./scripts/set-ev.sh,dst=/mnt/scripts/set-ev.sh \
    --mount=type=bind,src=./scripts/path-append.sh,dst=/mnt/scripts/path-append.sh \
    /mnt/nushell.sh
RUN --mount=type=bind,src=./codex.sh,dst=/mnt/codex.sh /mnt/codex.sh
# 2. Set up scripts into ~/.scripts and update PATH accordingly, (only explicit access to ~/.scripts)
RUN --mount=type=bind,src=./scripts.sh,dst=/mnt/scripts.sh --mount=type=bind,src=./scripts/,dst=/mnt/scripts/ /mnt/scripts.sh
# 3. Proceed with subsequent steps relying solely on the installed scripts in PATH.

# Set up environment variables
RUN --mount=type=bind,src=./env-vars.sh,dst=/mnt/env-vars.sh /mnt/env-vars.sh
# Set up tools
RUN --mount=type=bind,src=./tools.sh,dst=/mnt/tools.sh \
    --mount=type=bind,src=./tools.txt,dst=/mnt/tools.txt \
    --mount=type=bind,from=dotslash,target=/tools/dotslash \
    /mnt/tools.sh

# Claude DotSlash shim is installed by tools.sh; claude.sh may run `claude mcp add` etc.
RUN --mount=type=bind,src=./claude.sh,dst=/mnt/claude.sh /mnt/claude.sh
# Set up pass
RUN --mount=type=bind,src=./pass.sh,dst=/mnt/pass.sh /mnt/pass.sh
# Set up Git
RUN --mount=type=bind,src=./git.sh,dst=/mnt/git.sh /mnt/git.sh
# Set up dda
RUN --mount=type=bind,src=./dda.sh,dst=/mnt/dda.sh DDA_VERSION=${DDA_VERSION} /mnt/dda.sh
# Set up ddgl
RUN --mount=type=bind,src=./ddgl.sh,dst=/mnt/ddgl.sh /mnt/ddgl.sh
# Set up Docker
RUN --mount=type=bind,src=./docker.sh,dst=/mnt/docker.sh /mnt/docker.sh
# Set up fonts
RUN --mount=type=bind,src=./fonts.sh,dst=/mnt/fonts.sh /mnt/fonts.sh
# Set up editor integrations
RUN --mount=type=bind,src=./editors.sh,dst=/mnt/editors.sh /mnt/editors.sh

# Set up AWS
RUN --mount=type=bind,src=./aws.sh,dst=/mnt/aws.sh /mnt/aws.sh

# The build image intentionally leaves the Omnibus git cache location unset since CI no
# longer uses it, but dev envs persist the cache root as a Docker volume so every build
# output directory must resolve to a known path under it to survive across containers.
ENV OMNIBUS_GIT_CACHE_DIR="${XDG_CACHE_HOME}/omnibus/git-cache"

# This is where we store default configuration for the image
# which is used to seed the user's configuration.
ENV DD_DEFAULT_CONFIG_ROOT="/var/config/dd-defaults"
# Runtime config should target the persisted config root.
ENV XDG_CONFIG_HOME="${DD_BUILD_CONFIG_ROOT}"

# MCP
EXPOSE 9000

COPY init/ /init/
COPY default-vscode-extensions.json /etc/default-vscode-extensions.json
ENTRYPOINT ["/init/entrypoint.sh"]

# This is a variant used by Datadog-internal tooling.
FROM base AS workspace

ENV DD_TARGET_USER=bits
ENV DD_TARGET_GROUP=dog

# Set up user/group prerequisites.
RUN --mount=type=bind,src=./variants/workspaces/setup.sh,dst=/mnt/workspaces-setup.sh \
    /mnt/workspaces-setup.sh

# Unset XDG_DATA_HOME to avoid conflicts during the workspace provisioning.
ENV XDG_DATA_HOME=

# Finalization must happen last
RUN --mount=type=bind,src=./finalize.sh,dst=/mnt/finalize.sh /mnt/finalize.sh

# SSH
EXPOSE 22

# Run SSH server
CMD ["sleep", "infinity"]

# Bazelisk only downloads Bazel's JVM on first use. Keep a small private
# runtime for keytool so startup can validate the mounted trust store offline.
FROM ${BASE_IMAGE}:${BASE_IMAGE_TAG} AS bits-code-keytool

USER root

RUN apt-get update && \
    apt-get install -y --no-install-recommends openjdk-21-jdk-headless && \
    rm -rf /var/lib/apt/lists/* && \
    jlink --add-modules java.base,jdk.crypto.ec --strip-debug --no-header-files --no-man-pages \
        --compress=zip-6 --output /opt/keytool

# Use the build image's DDA and toolchains directly. Container exec does not
# inherit the login shell or environment of the entrypoint.
FROM ${BASE_IMAGE}:${BASE_IMAGE_TAG} AS bits-code

USER root

ENV HOME=/home/dd \
    USER=dd \
    LC_ALL=C.UTF-8 \
    LANG=C.UTF-8
ENV PATH="${DD_BUILD_INSTALL_ROOT}/conda/envs/ddpy3/bin:${HOME}/.local/bin:${PATH}" \
    DD_BITS_CODE=1 \
    DD_BAZEL_REMOTE_CACHE=off \
    DDA_CONFIG="${HOME}/.config/dda/config.toml" \
    DDA_INTERACTIVE=0 \
    DDA_TELEMETRY_ENABLED=0 \
    DDA_NO_DYNAMIC_DEPS=0 \
    OMNIBUS_FORCE_PACKAGES=1 \
    OMNIBUS_GIT_CACHE_DIR="${XDG_CACHE_HOME}/omnibus/git-cache" \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
ENV REQUESTS_CA_BUNDLE="${SSL_CERT_FILE}" CURL_CA_BUNDLE="${SSL_CERT_FILE}" GIT_SSL_CAINFO="${SSL_CERT_FILE}"

# Use the same public trust store password as the sandbox helper and keytool.
RUN mkdir -p "${HOME}/.config/dda" && \
    printf '[update]\nmode = "off"\n' > "${DDA_CONFIG}" && \
    printf '%s\n' '' \
        'startup --host_jvm_args=-Djavax.net.ssl.trustStore=/run/codegen-trust/java-cacerts' \
        'startup --host_jvm_args=-Djavax.net.ssl.trustStorePassword=changeit' >> /etc/bazel.bazelrc

COPY --from=bits-code-keytool /opt/keytool /opt/keytool
COPY --chmod=755 init/ensure-shared-roots.sh /init/
COPY --chmod=755 variants/bits-code/entrypoint.sh /init/
ENTRYPOINT ["/init/entrypoint.sh"]
CMD ["sleep", "infinity"]

# This is the standard image used by Agent dev env tooling and it
# MUST be the last stage in the file so that it's the default target.
FROM base AS standard

# Set up OpenSSH server
# IMPORTANT: make sure this comes last so Git operations don't use SSH during building
RUN --mount=type=bind,src=./ssh.sh,dst=/mnt/ssh.sh /mnt/ssh.sh

# Finalization must happen last
RUN --mount=type=bind,src=./finalize.sh,dst=/mnt/finalize.sh /mnt/finalize.sh

# SSH
EXPOSE 22

# Run SSH server
CMD ["/usr/local/sbin/sshd", "-D", "-e"]
