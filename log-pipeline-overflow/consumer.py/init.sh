#!/bin/bash
while ! python3 -c "import requests; r = requests.get('http://localhost:9200'); exit(0 if r.status_code == 200 else 1)" 2>/dev/null; do
    sleep 2
done

while ! python3 -c "import requests; r = requests.get('http://localhost:9200/app-logs-000001'); exit(0 if r.status_code == 200 else 1)" 2>/dev/null; do
    sleep 2
done

python3 -c "
import requests, json
res = requests.put(
    'http://localhost:9200/app-logs-000001/_settings',
    headers={'Content-Type': 'application/json'},
    json={'index': {'blocks': {'write': True}}}
)
print('Saboteur applied write block:', res.json())
"

echo "Write block applied to app-logs-000001."