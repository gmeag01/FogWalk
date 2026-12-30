#!/bin/bash
set -eu
script_dir="$(cd "$(dirname "$0")" && pwd -P)"
server_dir="$HOME/Documents/Codex/2026-12-16/new-chat-2/FogWalk/server"
if [[ "$script_dir" == */FogWalk/server && -f "$script_dir/build.gradle" ]]; then
  server_dir="$script_dir"
fi
if [[ ! -x "$server_dir/run-landmarks.sh" || ! -x "$server_dir/gradlew" ]]; then
  echo "FogWalk 서버 폴더를 찾을 수 없어요. 경로를 확인해 주세요."
  echo "$server_dir"
  exit 1
fi
cd "$server_dir"
echo "서버 폴더  $PWD"
export JAVA_HOME="$(/usr/libexec/java_home -v 21)"
export PATH="$JAVA_HOME/bin:$PATH"
if lsof -nP -iTCP:8443 -sTCP:LISTEN >/dev/null 2>&1; then
  echo '8443번 포트가 이미 사용 중이에요. 기존 서버를 확인해 주세요.'
  exit 1
fi
for required in .env .landmark-local/{access.properties,key.pem,cert.pem,host}; do
  if [[ ! -s "$required" ]]; then
    echo "서버 설정 파일이 없거나 비어 있어요. $PWD/$required"
    exit 1
  fi
done
echo "FogWalk · $(cat .landmark-local/host):8443"
echo 'Started FogwalkServerApplication 문구가 뜰 때까지 기다려 주세요.'
echo '인증 중에는 창을 열어 두세요. 종료하려면 Control+C를 누르세요.'
exec ./run-landmarks.sh
