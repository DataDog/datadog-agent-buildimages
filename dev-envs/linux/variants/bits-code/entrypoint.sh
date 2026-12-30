#!/bin/bash
set -euo pipefail
umask 0002

fail() {
    echo "Bits Code startup failed: $*" >&2
    exit 1
}

# Keep the named account and home used by DDA even when the checkout belongs
# to root. Only that case needs a non-unique UID.
uid="${HOST_UID:-$(id -u dd)}"
gid="${HOST_GID:-$uid}"
if [[ $(id -g dd) != "$gid" ]]; then
    getent group "$gid" >/dev/null || groupmod -g "$gid" dd
    usermod -g "$gid" dd
fi
if [[ $(id -u dd) != "$uid" ]]; then
    if [[ "$uid" == 0 ]]; then
        usermod -o -u 0 dd
    else
        usermod -u "$uid" dd
    fi
fi
chown -R dd: "$HOME"
# The helper's login shell would source dd's profile as root.
/bin/bash /init/ensure-shared-roots.sh

# Validate on every boot, including restarts with a replaced trust directory.
trust=/run/codegen-trust
for name in sandbox-proxy-ca.crt java-cacerts; do
    file="$trust/$name"
    [[ -f "$file" && -s "$file" && ! -L "$file" ]] || fail "missing public trust file $file"
    runuser -u dd -- test -r "$file" || fail "dd cannot read $file"
    options=$(findmnt -n -o VFS-OPTIONS -T "$file") || fail "cannot inspect mount for $file"
    [[ ",$options," == *,ro,* ]] || fail "mount $trust read-only"
done

# Keep the image's system and Datadog roots alongside the sandbox proxy CA.
proxy="$trust/sandbox-proxy-ca.crt"
openssl x509 -in "$proxy" -noout || fail "invalid proxy certificate"
install -m 0644 "$proxy" /usr/local/share/ca-certificates/bits-code-proxy.crt
update-ca-certificates
runuser -u dd -- openssl verify -trusted "$SSL_CERT_FILE" "$proxy" || fail "system trust lacks the proxy CA"
runuser -u dd -- /opt/keytool/bin/keytool -list -rfc -keystore "$trust/java-cacerts" -storepass changeit |
    openssl verify -trusted /dev/stdin "$proxy" || fail "invalid Java trust store or missing proxy CA"

# The Linux image's DDA pin in docker-bake.hcl predates DDA_TELEMETRY_ENABLED.
# Suppress first-command discovery only for the bootstrap invocation.
CI=1 runuser -u dd -- dda self telemetry disable

# DDA supplies a fresh tmpfs here on each start.
echo ready > /run/dda/ready
exec "$@"
