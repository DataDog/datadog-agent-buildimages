#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail

# Set up an isolated installation so the XDG_DATA_HOME directory can be used
# exclusively for user-installed tools and persisted as a named volume
export UV_PYTHON_INSTALL_DIR="${DD_BUILD_INSTALL_ROOT}/uv/base"
export UV_TOOL_DIR="${DD_BUILD_INSTALL_ROOT}/uv/venv"
export UV_TOOL_BIN_DIR="/usr/local/bin"

(
    umask 0002
    uv tool install "git+https://github.com/DataDog/datadog-agent-dev.git@${DDA_VERSION}"
    dda self telemetry disable
    dda config set update.mode check
    dda self dep sync -f mcp

    # Only the installed tool is needed. This must happen in the same layer as the
    # installation: the cleanup in finalize.sh hides the files but does not make
    # the image smaller.
    uv cache clean
)
