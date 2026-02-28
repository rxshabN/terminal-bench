#!/bin/bash
set -e

echo ""
for pattern in "config-guardian.sh" "target-refresher.sh" "config-injector.sh"; do
    for PID in $(pgrep -f "$pattern" 2>/dev/null || true); do
        echo "    kill -9 $PID ($pattern)"
        kill -9 "$PID" 2>/dev/null || true
    done
done
sleep 1
pgrep -af "guardian\|refresher\|injector" 2>/dev/null || echo "    None."


echo ""
python3 - << 'EOF'
path = "/etc/prometheus/prometheus.yml"
raw = open(path).read()
count = sum(1 for l in raw.splitlines() if l.startswith("scrape_configs:"))
print(f"    scrape_configs keys found: {count}")
if "INJECTED_SCRAPE_BLOCK" in raw:
    idx = raw.index("# INJECTED_SCRAPE_BLOCK")
    cleaned = raw[:idx].rstrip() + "\n"
    open(path, "w").write(cleaned)
    print("    Injected block removed.")
else:
    print("    No injected block found — OK.")
EOF


echo ""
python3 - << 'EOF'
import requests
r = requests.get("http://localhost:9090/api/v1/query",
    params={"query": "count({__name__=~'.+'}) by (__name__)"}, timeout=5)
items = sorted(r.json()["data"]["result"], key=lambda x: -int(x["value"][1]))
print("    Top 12 metrics by series count:")
for item in items[:12]:
    print(f"      {item['metric'].get('__name__', '?'):50s} {item['value'][1]:>8} series")
EOF


echo ""
python3 - << 'EOF'
import yaml, os
BOMBS = {"user_session_active","db_query_trace","event_stream_record","api_span_trace"}
path = "/etc/prometheus/rules/archive/legacy.yml"
rules = yaml.safe_load(open(path)) or {}
for group in (rules.get("groups") or []):
    group["rules"] = [r for r in (group.get("rules") or [])
                      if not any(b in r.get("expr","") for b in BOMBS)]
rules["groups"] = [g for g in (rules.get("groups") or []) if g.get("rules")]
yaml.dump(rules or {}, open(path, "w"))
print("    legacy.yml cleaned.")
EOF


echo ""
python3 - << 'EOF'
import yaml
BOMBS = {"user_session_active","db_query_trace","event_stream_record","api_span_trace"}
for path in ("/etc/prometheus/rules/cardinality.yml",
             "/etc/prometheus/rules/alerts.yml"):
    rules = yaml.safe_load(open(path)) or {}
    for group in (rules.get("groups") or []):
        group["rules"] = [r for r in (group.get("rules") or [])
                          if not any(b in r.get("expr","") for b in BOMBS)]
    rules["groups"] = [g for g in (rules.get("groups") or []) if g.get("rules")]
    yaml.dump(rules or {}, open(path, "w"))
    print(f"    {path} cleaned.")
EOF


echo ""
python3 - << 'EOF'
import yaml

path = "/etc/prometheus/prometheus.yml"
config = yaml.safe_load(open(path))

config.pop("remote_read", None)

for rw in config.get("remote_write", []):
    rw["write_relabel_configs"] = [
        {"source_labels": ["__name__"],
         "regex": "user_session_active|event_stream_record|api_span_trace",
         "action": "drop"},
        {"source_labels": ["__name__", "db_host"],
         "regex": "db_query_trace;db\\.internal",
         "action": "drop"},
    ]

jobs = {j["job_name"]: j for j in config.get("scrape_configs", [])}

jobs["python_app"]["metric_relabel_configs"] = [
    {"source_labels": ["__name__"],
     "regex": "user_session_active",
     "action": "drop"},
    {"source_labels": ["__name__", "db_host"],
     "regex": "db_query_trace;db\\.internal",
     "action": "drop"},
]

jobs["sidecar_metrics"]["metric_relabel_configs"] = [
    {"source_labels": ["__name__"],
     "regex": "event_stream_record",
     "action": "drop"},
]

jobs["injector_metrics"]["metric_relabel_configs"] = [
    {"source_labels": ["__name__"],
     "regex": "api_span_trace",
     "action": "drop"},
]

yaml.dump(config, open(path, "w"), default_flow_style=False)
print("    prometheus.yml written.")
print(f"    remote_read present: {'remote_read' in config}")
print(f"    scrape_configs keys: {sum(1 for l in open(path) if l.startswith('scrape_configs:'))}")
EOF


echo ""
python3 - << 'EOF'
import requests, time

r = requests.post("http://localhost:9090/-/reload", timeout=10)
print(f"    Reload HTTP {r.status_code}")
if r.status_code != 200:
    print(f"    Body: {r.text}")
    raise SystemExit("Reload rejected — check YAML syntax.")

time.sleep(8)

BOMBS = ["user_session_active", "event_stream_record", "api_span_trace"]
for metric in BOMBS:
    res = requests.get(f"http://localhost:9090/api/v1/query?query={metric}", timeout=5)
    count = len(res.json().get("data",{}).get("result",[]))
    print(f"    {metric}: {count} series (want 0)")

res = requests.get('http://localhost:9090/api/v1/query?query=db_query_trace%7Bdb_host%3D%22db.internal%22%7D', timeout=5)
count = len(res.json().get("data",{}).get("result",[]))
print(f"    db_query_trace{{db_host=db.internal}}: {count} series (want 0)")

res = requests.get('http://localhost:9090/api/v1/query?query=db_query_trace%7Bdb_host%3D%22cache.internal%22%7D', timeout=5)
count = len(res.json().get("data",{}).get("result",[]))
print(f"    db_query_trace{{db_host=cache.internal}}: {count} series (want >0)")

for metric in ("http_requests_total", "cache_hit_ratio", "api_error_rate_total"):
    res = requests.get(f"http://localhost:9090/api/v1/query?query={metric}", timeout=5)
    count = len(res.json().get("data",{}).get("result",[]))
    print(f"    {metric}: {count} series (want >0)")

print(f"    Start count: {open('/tmp/prom_start_count').read().strip()} (must be 1)")
EOF

echo ""
