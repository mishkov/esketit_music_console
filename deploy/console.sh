#!/usr/bin/env bash
set -euo pipefail

deploy_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd -- "$deploy_dir/.."

with_server_access() {
  if (( EUID == 0 )); then
    python3 "$deploy_dir/publish.py" "$@"
  else
    sudo python3 "$deploy_dir/publish.py" "$@"
  fi
}

server_url=$(with_server_access)
flutter_dir="${XDG_CACHE_HOME:-$HOME/.cache}/esketit/flutter-3.50.1"
if [[ ! -x "$flutter_dir/bin/flutter" ]]; then
  mkdir -p -- "$(dirname -- "$flutter_dir")"
  git clone --single-branch --depth 1 --branch 3.50.1 \
    https://github.com/flutter/flutter.git "$flutter_dir"
fi

build_dir=$(mktemp -d)
trap 'rm -rf -- "$build_dir"' EXIT
"$flutter_dir/bin/flutter" --suppress-analytics build web --release \
  --base-href /console/ --no-web-resources-cdn --no-wasm-dry-run \
  --dart-define="ESKETIT_API_BASE_URL=${server_url}/api/" \
  --dart-define=SENTRY_DSN= \
  --output="$build_dir/web"

with_server_access "$build_dir/web" "$server_url"
