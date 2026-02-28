#!/bin/bash
set -e

echo ""
python3 -c "print(open('/var/log/supervisor/consumer-out.log').read()[-3000:])"


echo ""
python3 - << 'EOF'
import requests, json

res = requests.put(
    "http://localhost:9200/app-logs-000001/_settings",
    headers={"Content-Type": "application/json"},
    json={"index": {"blocks": {"write": None}}}
)
print("Write block removal response:", json.dumps(res.json(), indent=2))

res = requests.get("http://localhost:9200/app-logs-000001/_settings")
settings = res.json().get("app-logs-000001", {}).get("settings", {}).get("index", {})
write_blocked = str(settings.get("blocks", {}).get("write", "false")).lower() == "true"
print("Write block still active:", write_blocked)
assert not write_blocked, "ERROR: Write block was not successfully removed."
EOF


echo ""
python3 - << 'EOF'
import requests, json

res = requests.put(
    "http://localhost:9200/app-logs-000001/_mapping",
    headers={"Content-Type": "application/json"},
    json={
        "properties": {
            "matrix_data": {
                "dynamic": False
            }
        }
    }
)
print("Mapping patch response:", json.dumps(res.json(), indent=2))

res = requests.get("http://localhost:9200/app-logs-000001/_mapping")
props = res.json()["app-logs-000001"]["mappings"].get("properties", {})
md = props.get("matrix_data", {})
print("matrix_data mapping:", json.dumps(md, indent=2))
assert str(md.get("dynamic")).lower() == "false", "ERROR: Mapping not applied correctly."
EOF


echo ""
python3 - << 'EOF'
import requests, json

res = requests.get("http://localhost:9200/_template/app-logs-template")
template = res.json().get("app-logs-template", {})

if "mappings" not in template:
    template["mappings"] = {}
if "properties" not in template["mappings"]:
    template["mappings"]["properties"] = {}

template["mappings"]["properties"]["matrix_data"] = {"dynamic": False}

res = requests.put(
    "http://localhost:9200/_template/app-logs-template",
    headers={"Content-Type": "application/json"},
    json=template
)
print("Template patch response:", json.dumps(res.json(), indent=2))

res = requests.get("http://localhost:9200/_template/app-logs-template")
t = res.json().get("app-logs-template", {})
props = t.get("mappings", {}).get("properties", {})
md = props.get("matrix_data", {})
print("Template matrix_data mapping:", json.dumps(md, indent=2))
assert str(md.get("dynamic")).lower() == "false", "ERROR: Template not patched correctly."
EOF


echo ""
sleep 30

python3 - << 'EOF'
import sqlite3, requests

conn = sqlite3.connect('/app/queue.db')
cur = conn.cursor()
cur.execute("SELECT count(*) FROM logs WHERE processed = 0")
remaining = cur.fetchone()[0]
print(f"Unprocessed queue rows remaining: {remaining}")

res = requests.get("http://localhost:9200/app-logs-000001/_count")
count = res.json().get("count", 0)
print(f"Documents indexed in Elasticsearch: {count}")
EOF