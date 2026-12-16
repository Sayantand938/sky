#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-8080}"
APP_NAME="${PORTLESS_NAME:-sky}"
die() { echo "start: $*" >&2; exit 1; }
# Both address families: Vite may listen on ::1 only.
busy() { ss -ltnH | awk '{print $4}' | grep -qE "[:.]$1\$"; }

[[ -d "$ROOT/apps/sky_web/node_modules" ]] || die "run npm install in apps/sky_web first"
busy "$PORT" && die "port $PORT is in use (set PORT to a free port)"
if command -v portless >/dev/null 2>&1 && [[ "${PORTLESS:-1}" != 0 ]]; then
  USE_PORTLESS=1
else
  USE_PORTLESS=0
  VITE_PORT="${VITE_PORT:-5173}"
  busy "$VITE_PORT" && die "port $VITE_PORT is in use"
fi
export SKY_PROXY_PORT="$PORT"
if [[ "$PORT" != 8080 ]]; then
  echo "start: backend on $PORT; Vite proxies /api there via SKY_PROXY_PORT" >&2
fi

pids=()
cleanup() { trap - EXIT INT TERM; kill "${pids[@]}" 2>/dev/null || true; wait || true; }
trap cleanup EXIT INT TERM

(cd "$ROOT/packages/sky_server" && PORT="$PORT" exec dart run bin/server.dart) & pids+=($!)
ready=
for _ in $(seq 160); do
  kill -0 "${pids[0]}" 2>/dev/null || die "the backend exited during startup"
  curl -fsS --max-time 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && ready=1 && break
  sleep 0.25
done
[[ -n "$ready" ]] || die "the backend did not become healthy"

if [[ "$USE_PORTLESS" == 1 ]]; then
  (cd "$ROOT/apps/sky_web" && portless "$APP_NAME" node_modules/.bin/vite) & pids+=($!)
else
  echo "start: http://localhost:$VITE_PORT" >&2
  (cd "$ROOT/apps/sky_web" && node_modules/.bin/vite --port "$VITE_PORT" --strictPort) & pids+=($!)
fi
wait -n || true   # either side dying stops both
