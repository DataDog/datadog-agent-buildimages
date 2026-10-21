#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail
PS4='+[$(date +%T.%3N)] '

# This file accumulates all startup logic from every tool and runs when the container starts. Certain tools
# need to be set up during the image entrypoint so that user volumes are available. For example, we need to
# modify the Starship prompt config but we also need the default to be what the user provides. In this case
# we copy what is in the volume to the proper location and then modify that.

# Seed persisted config with image defaults without overwriting user changes.
# New files should be writable by later build-shared users on persisted volumes.
cp -r --update=none --no-preserve=mode,ownership "${DD_DEFAULT_CONFIG_ROOT}/." "${XDG_CONFIG_HOME}/"

# The seeding above leaves an already-persisted Nushell config untouched, so the entries it
# generated for RVM would keep pointing GEM_HOME, GEM_PATH and PATH at /opt/dd/rvm, which the
# build image no longer has. Each of those entries is a single line mentioning that path.
# TODO: Remove once dev-env config volumes created before Ruby moved to /opt/dd/ruby are gone.
nu_config="${XDG_CONFIG_HOME}/nushell/config.nu"
if [[ -f "${nu_config}" ]]; then
    sed -i '\|/opt/dd/rvm|d' "${nu_config}"
fi

# Seed the generated SSH selection once because bind mounts do not satisfy OpenSSH permission checks.
shared_ssh_config="${DD_SHARED_DIR}/git-ssh/ssh_config"
if [[ -f "${shared_ssh_config}" ]]; then
    mkdir -p "${HOME}/.ssh"
    cp --update=none --no-preserve=mode,ownership "${shared_ssh_config}" "${HOME}/.ssh/dda_config"
    chmod 0600 "${HOME}/.ssh/dda_config"
fi

# Persist history files
for shell in sh bash zsh; do
    history_file="${DD_SHARED_DIR}/shell/${shell}/.${shell}_history"
    if [[ -f "${history_file}" ]]; then
        ln -s "${history_file}" "${HOME}/.${shell}_history"
    fi
done

if [[ -d "${DD_SHARED_DIR}/shell/nu" ]]; then
    nu_history_dir="${XDG_CONFIG_HOME}/nushell"
    find "${DD_SHARED_DIR}/shell/nu" -name "history.sqlite3*" -type f -print0 | while IFS= read -r -d '' history_file; do
        ln -s "${history_file}" "${nu_history_dir}/$(basename "${history_file}")"
    done
fi

if [[ -d "${DD_SHARED_DIR}/shell/claude" ]]; then
    claude_config_dir="${XDG_CONFIG_HOME}/claude"
    mkdir -p "${claude_config_dir}"
    find "${DD_SHARED_DIR}/shell/claude" -maxdepth 1 -type f -print0 | while IFS= read -r -d '' state_file; do
        ln -sf "${state_file}" "${claude_config_dir}/$(basename "${state_file}")"
    done
fi

if [[ -d "${DD_SHARED_DIR}/shell/codex" ]]; then
    codex_home="${XDG_CONFIG_HOME}/codex"
    mkdir -p "${codex_home}"
    find "${DD_SHARED_DIR}/shell/codex" -maxdepth 1 -type f -print0 | while IFS= read -r -d '' state_file; do
        ln -sf "${state_file}" "${codex_home}/$(basename "${state_file}")"
    done
fi

# Remove annoying container indicator from prompt:
# https://github.com/starship/starship/issues/6174
if [[ -f "${DD_SHARED_DIR}/shell/starship.toml" ]]; then
    cp "${DD_SHARED_DIR}/shell/starship.toml" "${XDG_CONFIG_HOME}/starship.toml"
fi
cat <<'EOF' >> "${XDG_CONFIG_HOME}/starship.toml"
[container]
disabled = true
EOF
# https://github.com/starship/starship/issues/896
set-ev STARSHIP_CONFIG "${XDG_CONFIG_HOME}/starship.toml"



# Persist remote SSH servers for VS Code-based editors
vscode_editors_root="${XDG_DATA_HOME}/editors"
if [[ ! -d "${vscode_editors_root}" ]]; then
    mkdir -p "${vscode_editors_root}"
    # Link each top level server directory in the home directory to the data root
    for server_dir in ".vscode-server" ".cursor-server"; do
        # The name of the persisted data directory is the part of the server directory name
        # between the leading dot and the first hyphen
        persisted_name="${server_dir#.}"
        persisted_name="${persisted_name%%-*}"
        persisted_data_dir="${vscode_editors_root}/${persisted_name}"
        mkdir -p "${persisted_data_dir}"
        ln -s "${persisted_data_dir}" "${HOME}/${server_dir}"
    done
fi

# Configure gfold
gfold -d classic "${DD_REPO_ROOT}" --dry-run > "${XDG_CONFIG_HOME}/gfold.toml"

# Configure pass
# NOTE: We create a separate gpg dir for pass, and configure pass to always use that gpg
# homedir. This ensures we don't conflict with a forwarded gpg-agent
export PASS_GPG_HOME=${XDG_CONFIG_HOME}/.config/password-store/gpg
export PASSWORD_STORE_GPG_OPTS="--homedir ${PASS_GPG_HOME}"
export PASSWORD_STORE_DIR="${XDG_CONFIG_HOME}/.config/password-store"
mkdir -m 700 -p ${PASS_GPG_HOME}

gpg --homedir ${PASS_GPG_HOME} --batch --passphrase '' --quick-generate-key --yes password-store
pass init "password-store"
set-ev PASSWORD_STORE_GPG_OPTS "--homedir ${PASS_GPG_HOME}"
set-ev PASSWORD_STORE_DIR "${PASSWORD_STORE_DIR}"

# A headless container has no OS keychain, so point aws-vault at the pass store configured above.
set-ev AWS_VAULT_BACKEND "pass"

# Reset saved data/cache directories from previous runs
dda config restore

# Configure telemetry if enabled
set +x
if [[ -n "${DDA_TELEMETRY_API_KEY:-}" ]]; then
    # Avoid exposing the API key in startup logs while persisting it for later sessions.
    set-ev DDA_TELEMETRY_API_KEY "${DDA_TELEMETRY_API_KEY}"
    dda self telemetry enable
fi
set -x
