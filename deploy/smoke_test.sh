#!/usr/bin/env bash
set -euo pipefail

image=${1:?Pass the locally built console image.}
server_dir=/opt/esketit-compose
caddy_image=caddy:2.11.9-alpine

# Only run on a disposable host without an existing server installation.
sudo mkdir "$server_dir"
work=$(mktemp -d)
network="esketit-console-test-$$"
proxy="$network-proxy"
api="$network-api"
volume="$network-config"
cleanup() {
  docker rm -f "$proxy" "$api" >/dev/null 2>&1 || true
  docker volume rm "$volume" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null 2>&1 || true
  sudo rm -f -- "$server_dir/Caddyfile" "$server_dir/state.json" "$server_dir/deploy.lock"
  sudo rmdir "$server_dir"
  rm -rf -- "$work"
}
trap cleanup EXIT

cat <<'EOF' | sudo tee "$server_dir/Caddyfile" >/dev/null
{
	admin off
	skip_install_trust
}

localhost {
	tls internal
	@agentInternal path /api/agent-internal /api/agent-internal/*
	respond @agentInternal 404
	reverse_proxy api:8080
}
EOF
printf '%s\n' '{"address":"localhost","admin_ready":true,"pending":null}' \
  | sudo tee "$server_dir/state.json" >/dev/null
cat > "$work/api.Caddyfile" <<'EOF'
:8080 {
	respond /healthz `{"status":"ok"}`
	respond /api/test api
}
EOF

docker network create "$network" >/dev/null
docker run -d --name "$api" --network "$network" --network-alias api \
  --volume "$work/api.Caddyfile:/etc/caddy/Caddyfile:ro" "$caddy_image" >/dev/null
docker run -d --name "$proxy" --network "$network" --publish 127.0.0.1:443:443 \
  --label com.docker.compose.project=esketit-music --label com.docker.compose.service=caddy \
  --volume "$server_dir/Caddyfile:/etc/caddy/Caddyfile:ro" \
  --volume "$volume:/config" "$caddy_image" >/dev/null

ca="$work/caddy-root.crt"
for _ in {1..30}; do
  if docker cp "$proxy:/data/caddy/pki/authorities/local/root.crt" "$ca" 2>/dev/null \
    && curl --cacert "$ca" -fsS https://localhost/healthz >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

sudo env CURL_CA_BUNDLE="$ca" ./deploy/console.sh --local-image "$image"
sudo env CURL_CA_BUNDLE="$ca" ./deploy/console.sh --local-image "$image"
curl --cacert "$ca" -fsS https://localhost/console/ > "$work/index.html"
grep -Fq '<base href="/console/">' "$work/index.html"
curl --cacert "$ca" -fsS https://localhost/console/main.dart.js > "$work/main.dart.js"
test -s "$work/main.dart.js"
test "$(curl --cacert "$ca" -fsS https://localhost/api/test)" = 'api'
test "$(curl --cacert "$ca" -sS -o /dev/null -w '%{http_code}' \
  https://localhost/api/agent-internal/test)" = '404'
