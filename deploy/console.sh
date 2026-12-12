#!/usr/bin/env bash
set -euo pipefail

deploy_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if (( EUID != 0 )); then
  exec sudo python3 "$deploy_dir/publish.py" "$@"
fi
exec python3 "$deploy_dir/publish.py" "$@"
