#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
root="$PWD"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$root/Data/Korea.districts" "$tmp/"
cd "$tmp"
xcrun clang -I"$root/H3/include" -c "$root"/H3/lib/*.c
xcrun swiftc -module-cache-path "$tmp/modules" -import-objc-header "$root/H3/include/h3api.h" "$root/App/Exploration.swift" "$root/App/Sessions.swift" "$root/App/Districts.swift" "$root/Tests/Route.swift" "$root/Tests/Check.swift" *.o -o check
./check "$tmp/demo.store"
./check "$tmp/demo.store" reopen
