#!/usr/bin/env bash
set -euo pipefail

image=${1:?Pass the locally built console image.}
address=${2:-localhost}
bind_ip=${3:-127.0.0.1}
url="https://$address"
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
  sudo rm -f -- "$server_dir/Caddyfile" "$server_dir/Caddyfile.new" \
    "$server_dir/state.json" "$server_dir/deploy.lock"
  sudo rmdir "$server_dir"
  rm -rf -- "$work"
}
trap cleanup EXIT

cat <<EOF | sudo tee "$server_dir/Caddyfile" >/dev/null
{
	admin off
	skip_install_trust
	default_sni $address
}

$address {
	tls internal
	@agentInternal path /api/agent-internal /api/agent-internal/*
	respond @agentInternal 404
	reverse_proxy api:8080
}
EOF
printf '{"address":"%s","admin_ready":true,"pending":null}\n' "$address" \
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
docker run -d --name "$proxy" --network "$network" --publish "$bind_ip:443:443" \
  --label com.docker.compose.project=esketit-music --label com.docker.compose.service=caddy \
  --volume "$server_dir/Caddyfile:/etc/caddy/Caddyfile:ro" \
  --volume "$volume:/config" "$caddy_image" >/dev/null

ca="$work/caddy-root.crt"
https=(curl --noproxy '*' --cacert "$ca" --max-time 5 -fsS)
for _ in {1..30}; do
  if docker cp "$proxy:/data/caddy/pki/authorities/local/root.crt" "$ca" 2>/dev/null \
    && "${https[@]}" "$url/healthz" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

if [[ "$bind_ip" != 127.0.0.1 ]] && "${https[@]}" \
  --connect-to "$address:443:127.0.0.1:443" "$url/healthz" >/dev/null 2>&1; then
  echo 'Expected the server to be reachable only at its configured address.' >&2
  exit 1
fi

# An atomic host-side edit leaves the running file bind mount on the old inode.
sudo cp -- "$server_dir/Caddyfile" "$server_dir/Caddyfile.new"
sudo mv -- "$server_dir/Caddyfile.new" "$server_dir/Caddyfile"
before=$(docker inspect --format '{{.State.StartedAt}}' "$proxy")
sudo env CURL_CA_BUNDLE="$ca" ./deploy/console.sh --local-image "$image"
after_install=$(docker inspect --format '{{.State.StartedAt}}' "$proxy")
test "$before" != "$after_install"
sudo env CURL_CA_BUNDLE="$ca" ./deploy/console.sh --local-image "$image"
test "$(docker inspect --format '{{.State.StartedAt}}' "$proxy")" = "$after_install"
"${https[@]}" "$url/console/" > "$work/index.html"
grep -Fq '<base href="/console/">' "$work/index.html"
"${https[@]}" "$url/console/main.dart.js" > "$work/main.dart.js"
test -s "$work/main.dart.js"
test "$("${https[@]}" "$url/api/test")" = 'api'
test "$("${https[@]}" --no-fail -o /dev/null -w '%{http_code}' \
  "$url/api/agent-internal/test")" = '404'
