#!/bin/bash
set -eu
cd "$(dirname "$0")"
umask 077
host="$(scutil --get LocalHostName).local"
dir=.landmark-local
ios=../ios/FogExplorer/Config/Local.xcconfig
git check-ignore -q "$ios" && git check-ignore -q .env || exit 1
mkdir -p "$dir"
git check-ignore -q "$dir/key.pem" || exit 1
if [ ! -s "$dir/cert.pem" ] || [ ! -s "$dir/key.pem" ] || [ "$(cat "$dir/host" 2>/dev/null || true)" != "$host" ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=$host" \
    -addext "subjectAltName=DNS:$host" -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>/dev/null
  echo "$host" > "$dir/host"
fi
pin=$(openssl x509 -in "$dir/cert.pem" -outform DER | openssl dgst -sha256 -binary | xxd -p | tr -d "\n")
if [ ! -s "$dir/access.properties" ]; then
  printf 'LANDMARK_ACCESS=%s\n' "$(openssl rand -hex 32)" > "$dir/access.properties"
fi
access=$(cut -d= -f2 "$dir/access.properties")
touch "$ios"
sed -E -i '' '/^LANDMARK_(HOST|ACCESS|PIN) *=/d' "$ios"
printf 'LANDMARK_HOST = %s\nLANDMARK_ACCESS = %s\nLANDMARK_PIN = %s\n' "$host" "$access" "$pin" >> "$ios"
cert=$(openssl x509 -in "$dir/cert.pem" -outform DER | openssl base64 -A)
printf '{"LANDMARK_HOST":"%s","LANDMARK_ACCESS":"%s","LANDMARK_CERT":"%s"}\n' "$host" "$access" "$cert" > "$dir/android.json"
