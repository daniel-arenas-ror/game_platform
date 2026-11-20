#!/usr/bin/env bash
# Every request from the devices (IPs) that touched one room, in time order, from Caddy's access log
# (up to 30 days). Read-only. Shows how a phone moved between pages (join, lobby, playing, other tabs).
# Images and icons are left out. AWS cuts the output at about 24,000 characters: pass a start time
# (UTC, as printed) to see a later part. Device names (D1, D2…) stay the same either way.
# Usage: AWS_PROFILE=… script/aws_room_trace.sh N77A ["11-20 01:06"]
set -euo pipefail
cd "$(dirname "$0")/.."

CODE=$(echo "${1:?room code}" | tr '[:lower:]' '[:upper:]')
FROM=${2:-}

read -r -d '' REPORT <<'PY' || true
import json, sys, datetime
code = sys.argv[1]
start = sys.argv[2] if len(sys.argv) > 2 else ""
STATIC = (".webp", ".png", ".svg", ".jpg", ".ico", ".js", ".css")
rows = []
for line in sys.stdin:
    try:
        e = json.loads(line)
    except ValueError:
        continue
    r = e.get("request", {})
    ip = r.get("client_ip") or r.get("remote_ip") or "?"
    ua = (r.get("headers", {}).get("User-Agent") or ["?"])[0]
    rows.append((e.get("ts", 0), ip, r.get("method", ""), r.get("host", ""), r.get("uri", ""), e.get("status", ""), ua))

ips = {ip for _, ip, _, _, uri, _, _ in rows if code in uri.upper()}
if not ips:
    sys.exit(f"No request mentions {code}")
mine = sorted(row for row in rows if row[1] in ips)
first = min(ts for ts, _, _, _, uri, _, _ in mine if code in uri.upper())
uas = {}
for ts, ip, method, host, uri, status, ua in mine:
    if not first - 3600 <= ts <= first + 3 * 3600:  # from an hour before the room to 3 hours after
        continue
    key = (ip, ua)
    uas.setdefault(key, f"D{len(uas) + 1}")
    when = datetime.datetime.fromtimestamp(ts, datetime.timezone.utc).strftime("%m-%d %H:%M:%S")
    if when < start or uri.split("?")[0].endswith(STATIC):
        continue
    print(f"{when} {uas[key]:>3} {status} {method:6} {host:22} {uri[:90]}")
print()
for (ip, ua), name in uas.items():
    print(f"{name}: {ip}  {ua[:140]}")
PY

script/aws_run.sh "$(cat <<SH
cat > /tmp/room_trace.py <<'EOF'
$REPORT
EOF
C=\$(docker ps -qf name=caddy | head -1)
docker exec \$C sh -c 'zcat /data/logs/*.gz 2>/dev/null; cat /data/logs/access.log' | python3 /tmp/room_trace.py $CODE '$FROM'
SH
)"
