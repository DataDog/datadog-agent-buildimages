#!/bin/bash
# Run against the built target without contacting a registry or a sandbox.
set -euo pipefail
image=${1:?Pass the local bits-code image}
volume=$(docker volume create)
container=
cleanup() {
    if [[ -n "$container" ]]; then
        docker rm -fv "$container" >/dev/null
    fi
    docker volume rm "$volume" >/dev/null
}
trap cleanup EXIT

trust() {
    docker run -i --rm --network none --entrypoint bash -v "$volume:/trust" "$image" -eus -- "$@"
}

prepare() {
    trust "$1" <<'SCRIPT'
        openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 \
            -subj "/CN=$1" -keyout /dev/null -out /trust/sandbox-proxy-ca.crt
        /opt/keytool/bin/keytool -importcert -noprompt -alias test-proxy -storetype "$1" \
            -keystore /trust/new-store -storepass changeit -file /trust/sandbox-proxy-ca.crt
        mv /trust/new-store /trust/java-cacerts
        chmod 644 /trust/*
SCRIPT
}

start() {
    local uid=$1 mode=$2
    shift 2
    docker run --network none --init --tmpfs /run/dda -e "HOST_UID=$uid" -e "HOST_GID=$uid" \
        -v "$volume:/run/codegen-trust:$mode" "$@"
}

wait_for_ready() {
    local i
    for ((i = 0; i < 60; i++)); do
        if docker exec --user dd "$container" grep -qx ready /run/dda/ready 2>/dev/null; then
            return
        fi
        [[ $(docker inspect --format '{{.State.Running}}' "$container") == true ]] || break
        sleep 1
    done
    docker logs "$container"
    exit 1
}

check_ready() {
    wait_for_ready
    docker exec --user dd "$container" bash -euc '
        test "$DD_BAZEL_REMOTE_CACHE" = off
        test "$(id -u)" = "$HOST_UID"
        test "$(id -g)" = "$HOST_GID"
        test "$(getent passwd dd | cut -d: -f6)" = /home/dd
        test -w "$HOME"
        test -w "$DD_BUILD_DATA_ROOT"
        test -w "$DD_BUILD_CACHE_ROOT"
        dda --version
        for bundle in "$SSL_CERT_FILE" "$REQUESTS_CA_BUNDLE" "$CURL_CA_BUNDLE" "$GIT_SSL_CAINFO"; do
            test "$bundle" = /etc/ssl/certs/ca-certificates.crt
        done
        openssl verify -trusted "$SSL_CERT_FILE" /run/codegen-trust/sandbox-proxy-ca.crt
        internal=$(find /usr/local/share/ca-certificates/datadog -name "*.crt" -print -quit)
        openssl verify -partial_chain -no_check_time -trusted "$SSL_CERT_FILE" "$internal"
        grep -Fxq "startup --host_jvm_args=-Djavax.net.ssl.trustStore=/run/codegen-trust/java-cacerts" /etc/bazel.bazelrc
        grep -Fxq "startup --host_jvm_args=-Djavax.net.ssl.trustStorePassword=changeit" /etc/bazel.bazelrc
        ! command -v sshd
    '
}

reject() {
    local mode=$1 reason=$2 output
    if output=$(start 12345 "$mode" --rm "$image" true 2>&1); then
        echo "Expected startup to reject $reason" >&2
        exit 1
    fi
    grep -Fq "$reason" <<< "$output" || { echo "$output" >&2; exit 1; }
}

prepare JKS
for uid in 0 12345; do
    container=$(start "$uid" ro -d --mount type=volume,dst=/var/lib/dd,volume-nocopy \
        --mount type=volume,dst=/var/cache/dd,volume-nocopy "$image")
    check_ready
    if [[ $uid == 12345 ]]; then
        # Privileged startup must not evaluate the runtime user's profile.
        docker exec --user dd "$container" bash -c 'echo "exit 42" >> "$HOME/.profile"'
        docker stop -t 0 "$container" >/dev/null
        prepare PKCS12
        docker start "$container" >/dev/null
        check_ready
    fi
    docker rm -fv "$container" >/dev/null
    container=
done
reject rw "read-only"
trust <<< 'chmod 600 /trust/java-cacerts'
reject ro "dd cannot read"
trust <<< 'chmod 644 /trust/java-cacerts; mv /trust/java-cacerts /trust/saved'
reject ro "missing public trust file"
trust <<< 'echo invalid > /trust/java-cacerts'
reject ro "invalid Java trust store"
trust <<'SCRIPT'
    mv /trust/saved /trust/java-cacerts
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 \
        -subj /CN=OtherProxy -keyout /dev/null -out /trust/sandbox-proxy-ca.crt
SCRIPT
reject ro "missing proxy CA"
trust <<< 'echo invalid > /trust/sandbox-proxy-ca.crt'
reject ro "invalid proxy certificate"
