import sqlite3, requests, json, time

while True:
    try:
        res = requests.get("http://localhost:9200")
        if res.status_code == 200: break
    except: pass
    time.sleep(2)

res = requests.get("http://localhost:9200/_template/app-logs-template")
if res.status_code == 404:
    requests.put("http://localhost:9200/_template/app-logs-template", json={
        "index_patterns": ["app-logs-*"],
        "settings": {"index.mapping.total_fields.limit": 20}
    })
    requests.put("http://localhost:9200/app-logs-000001")

conn = sqlite3.connect('/app/queue.db', isolation_level=None)

while True:
    cur = conn.cursor()
    cur.execute("SELECT id, payload FROM logs WHERE processed = 0 ORDER BY id ASC LIMIT 50")
    rows = cur.fetchall()
    if not rows:
        time.sleep(2)
        continue

    bulk_data = ""
    for r in rows:
        bulk_data += json.dumps({"index": {"_index": "app-logs-000001"}}) + "\n"
        bulk_data += r[1] + "\n"

    try:
        res = requests.post("http://localhost:9200/_bulk", data=bulk_data, headers={"Content-Type": "application/x-ndjson"})
        resp_json = res.json()

        if resp_json.get("errors"):
            err = resp_json["items"][0]["index"].get("error", {})
            print(f"CRITICAL: Bulk indexing rejected. Error: {err}")
            time.sleep(5)  
        else:
            ids = [str(r[0]) for r in rows]
            conn.execute(f"UPDATE logs SET processed = 1 WHERE id IN ({','.join(ids)})")
            print(f"Successfully processed {len(rows)} logs.")
    except Exception as e:
        print(f"Connection error: {e}")
        time.sleep(5)