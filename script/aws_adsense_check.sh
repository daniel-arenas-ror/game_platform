#!/usr/bin/env bash
# What Google's ad crawlers got from us, and whether the server had trouble. Read-only.
# Reads Caddy's access log (up to 30 days), container restarts, OOM kills, memory and CPU credits.
# Usage: script/aws_adsense_check.sh [days] [from] [to]   (days default 30; from/to = UTC "YYYY-MM-DD HH:MM"
#        list every ad-crawler request in that window, e.g. script/aws_adsense_check.sh 7 "2026-11-13 00:00" "2026-11-14 03:00")
set -euo pipefail
cd "$(dirname "$0")/.."

DAYS=${1:-30}
FROM=${2:-}
TO=${3:-}
tf() { terraform -chdir=terraform output -raw "$1"; }
REGION=$(tf aws_region)
INSTANCE_ID=$(tf instance_id)

# Python on the host turns Caddy's JSON lines into: crawler hits per day, every non-2xx/3xx answer they
# got, slow answers to them, and 5xx answers to anyone grouped by hour (a 502 burst = the app was down).
REPORT=$(cat <<'PY' | base64 | tr -d '\n'
import json, sys, time, collections
import calendar
days = int(sys.argv[1]); since = time.time() - days * 86400
def utc(s): return calendar.timegm(time.strptime(s, "%Y-%m-%d %H:%M")) if s else None
w_from, w_to = utc(sys.argv[2] if len(sys.argv) > 2 else ""), utc(sys.argv[3] if len(sys.argv) > 3 else "")
window = []
# Google's published crawler/fetcher IP ranges: catches Google visits whatever User-Agent they send.
import ipaddress, urllib.request
NETS = []
CRAWL = "https://developers.google.com/static/crawling/ipranges/"
for f in [CRAWL + n + ".json" for n in ("common-crawlers", "special-crawlers", "user-triggered-fetchers", "user-triggered-fetchers-google")] + ["https://www.gstatic.com/ipranges/goog.json"]:
    try:
        data = json.load(urllib.request.urlopen(f, timeout=10))
        NETS += [ipaddress.ip_network(x.get("ipv4Prefix") or x.get("ipv6Prefix")) for x in data["prefixes"]]
    except Exception as e: print(f"(could not load {f}: {e})")
# goog.json includes Google Cloud, where anyone's bots run: drop the cloud.json ranges.
CLOUD = []
try:
    data = json.load(urllib.request.urlopen("https://www.gstatic.com/ipranges/cloud.json", timeout=10))
    CLOUD = [ipaddress.ip_network(x.get("ipv4Prefix") or x.get("ipv6Prefix")) for x in data["prefixes"]]
except Exception as e: print(f"(could not load cloud.json: {e})")
def from_google(ip):
    try: a = ipaddress.ip_address(ip)
    except ValueError: return False
    return any(a in n for n in NETS if n.version == a.version) and not any(a in n for n in CLOUD if n.version == a.version)
detail = []
gip = collections.Counter()
BOTS = ("Mediapartners-Google", "Google-Display-Ads-Bot", "AdsBot-Google", "Google-Adwords", "Googlebot", "Google-InspectionTool", "Google-Site-Verification")
hits = collections.Counter(); bad = []; slow = []; err5 = collections.Counter(); first5 = {}
for line in sys.stdin:
    try: d = json.loads(line)
    except Exception: continue
    ts = d.get("ts", 0)
    if ts < since: continue
    r = d.get("request", {}); st = d.get("status", 0); dur = d.get("duration", 0)
    ua = (r.get("headers", {}).get("User-Agent") or [""])[0]
    when = time.strftime("%m-%d %H:%M:%S", time.gmtime(ts))
    bot = next((b for b in BOTS if b in ua), None)
    if NETS and from_google(r.get("remote_ip", "")) and bot != "Googlebot":
        gip[(time.strftime("%m-%d", time.gmtime(ts)), ua[:90], r.get("host"), st)] += 1
        if w_from and w_from <= ts <= (w_to or 1e12) and (st != 200 or r.get("host", "").startswith("www.")):
            h = r.get("headers", {})
            detail.append(f"{when} {st} {r.get('method')} {'https' if 'tls' in r else 'http'}://{r.get('host')}{r.get('uri')} {r.get('proto')} ip={r.get('remote_ip')}\n"
                          f"    UA={ua}\n    Accept={(h.get('Accept') or ['-'])[0]} Lang={(h.get('Accept-Language') or ['-'])[0]}")
    if bot:
        hits[(time.strftime("%m-%d", time.gmtime(ts)), bot, r.get("host"), st)] += 1
        if w_from and w_from <= ts <= (w_to or 1e12) and bot != "Googlebot":
            window.append(f"{when} {bot:<22} {st} {dur:5.2f}s {r.get('proto','')} {r.get('remote_ip','')} {r.get('host')}{r.get('uri')}")
        if st >= 400 or st == 0: bad.append(f"{when} {bot} {st} {r.get('host')}{r.get('uri')}")
        if dur > 5: slow.append(f"{when} {bot} {dur:.1f}s {st} {r.get('host')}{r.get('uri')}")
    if st >= 500:
        h = time.strftime("%m-%d %H:00", time.gmtime(ts)); err5[(h, st)] += 1
        first5.setdefault((h, st), f"{when} {r.get('uri','')[:60]}")
print("== Google crawler hits (UTC day, bot, host, status: count)")
for k in sorted(hits): print(*k, ":", hits[k])
print("\n== Requests from Google IP ranges (any User-Agent but Googlebot): UTC day, UA, host, status: count")
for k in sorted(gip): print(*k, ":", gip[k])
if not gip: print("none")
if w_from:
    print(f"\n== Google-IP (not Cloud) requests in the window that were not a plain 200, or went to www: {len(detail)}")
    if len(detail) > 120: print(f"(first 60 and last 60)"); detail = detail[:60] + ["..."] + detail[-60:]
    print("\n".join(detail) or "none")
    print(f"\n== Every ad-crawler request (not Googlebot) {sys.argv[2]} to {sys.argv[3] if len(sys.argv) > 3 else 'now'} UTC: {len(window)}")
    print("\n".join(window[-300:]) or "none")
print("\n== Crawler requests that got an error"); print("\n".join(bad[-80:]) or "none")
print("\n== Crawler requests slower than 5s"); print("\n".join(slow[-40:]) or "none")
print("\n== 5xx to anyone, per UTC hour (502/503/504 = app down or restarting)")
for k in sorted(err5): print(*k, ":", err5[k], " first:", first5[k])
if not err5: print("none")
PY
)

script/aws_run.sh "echo $REPORT | base64 -d > /tmp/adsense_report.py
C=\$(docker ps -qf name=caddy | head -1)
docker exec \$C sh -c 'zcat /data/logs/*.gz 2>/dev/null; cat /data/logs/access.log' | python3 /tmp/adsense_report.py $DAYS '$FROM' '$TO'
rm -f /tmp/adsense_report.py
echo; echo '== containers (Status shows time since the last start)'
docker ps --format '{{.Names}}  {{.Status}}'
for c in \$(docker ps -q); do docker inspect -f '{{.Name}} restarts={{.RestartCount}} started={{.State.StartedAt}} oomkilled={{.State.OOMKilled}}' \$c; done
echo; echo '== OOM kills (kernel log)'; journalctl -k --since '$DAYS days ago' --no-pager 2>/dev/null | grep -i -E 'out of memory|oom-kill|killed process' | tail -20 || true
echo; echo '== memory'; free -m; echo; uptime"

echo
echo "== CPU credits, last 7 days (t4g.micro; near 0 = CPU throttled, the site slows to a crawl)"
for metric in "CPUCreditBalance Minimum" "CPUUtilization Maximum" "StatusCheckFailed Maximum"; do
  set -- $metric
  aws cloudwatch get-metric-statistics --region "$REGION" --namespace AWS/EC2 --metric-name "$1" \
    --dimensions "Name=InstanceId,Value=$INSTANCE_ID" --statistics "$2" --period 3600 \
    --start-time "$(date -u -v-7d +%Y-%m-%dT%H:%M:%SZ)" --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" |
    jq -r --arg m "$1" --arg s "$2" '[.Datapoints[][$s]] | "\($m): lowest \(min), highest \(max) (hourly \($s))"'
done
