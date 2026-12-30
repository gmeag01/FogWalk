#!/bin/bash
set -eu
cd "$(dirname "$0")"
# Pass the current shell's HTTP CONNECT proxy only to the demo JVM.
opts=(-Djava.net.preferIPv4Stack=true)
if [[ "${HTTPS_PROXY:-}" =~ ^http://127\.0\.0\.1:([0-9]+)/?$ ]]; then
  opts+=(-Dhttps.proxyHost=127.0.0.1 "-Dhttps.proxyPort=${BASH_REMATCH[1]}")
fi
export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} ${opts[*]}"
exec ./gradlew --no-daemon bootRun --args='--spring.profiles.active=landmark-demo'
