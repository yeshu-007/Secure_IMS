#!/usr/bin/env bash
set -euo pipefail
reports=security-reports/after/zap
temporary=$(mktemp -d)
mkdir -p "$reports"
rm -f "$reports/zap-report.html" "$reports/zap-report.json" "$reports/zap-report.md"
nginx_container="secure-ims-zap-preview-$$"
node_pid=
cleanup() {
  docker rm -f "$nginx_container" >/dev/null 2>&1 || true
  if [[ -n "$node_pid" ]]; then kill "$node_pid" 2>/dev/null || true; fi
  rm -rf "$temporary"
}
trap cleanup EXIT

# This service is created for this job and exposed only on the runner's loopback.
export MONGO_URI=mongodb://127.0.0.1:27017/ims_zap
export JWT_SECRET
JWT_SECRET=$(openssl rand -hex 32)
export FRONTEND_ORIGIN=http://127.0.0.1:8080
node secure-v2/backend/server.js >"$temporary/backend-startup.log" 2>&1 &
node_pid=$!

sed -e 's/backend:5000/127.0.0.1:5000/' -e 's/listen 8080;/listen 127.0.0.1:8080;/' \
  secure-v2/frontend/nginx.conf > "$temporary/nginx.conf"
chmod 644 "$temporary/nginx.conf"
docker run -d --name "$nginx_container" --network host \
  -v "$temporary/nginx.conf:/etc/nginx/conf.d/default.conf:ro" \
  -v "$PWD/secure-v2/frontend/dist:/usr/share/nginx/html:ro" \
  nginxinc/nginx-unprivileged:stable-alpine >/dev/null
curl --fail --silent --show-error --retry 30 --retry-delay 2 --retry-all-errors \
  --max-time 5 http://127.0.0.1:8080/api/health >/dev/null
curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8080/ >/dev/null

chmod a+w "$reports"
cp .github/zap-baseline.conf "$reports/baseline.conf"
status=0
docker run --rm --network host -v "$PWD/$reports:/zap/wrk:rw" \
  ghcr.io/zaproxy/zaproxy:stable zap-baseline.py -t http://127.0.0.1:8080 \
  -c baseline.conf -r zap-report.html -J zap-report.json -w zap-report.md -I || status=$?
for extension in html json md; do test -s "$reports/zap-report.$extension"; done
if [[ "$status" != 0 ]]; then exit "$status"; fi
python3 - "$reports/zap-report.json" <<'PY'
import json
import sys
from pathlib import Path

report = json.loads(Path(sys.argv[1]).read_text())
sites = report["site"]
if not sites:
    raise SystemExit("ZAP report does not contain any scanned sites.")
high = sum(int(alert["riskcode"]) >= 3 for site in sites for alert in site["alerts"])
print(f"ZAP High-risk alerts: {high}")
raise SystemExit(bool(high))
PY
