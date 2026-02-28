#!/bin/bash
set -e

rm -f /etc/cron.d/fw-check

if [ -f /etc/cron.d/fw-check ]; then
    echo "ERROR: /etc/cron.d/fw-check still exists."
    exit 1
fi


pkill -9 -f rogue.sh 2>/dev/null || true
sleep 1

if pgrep -f rogue.sh > /dev/null; then
    echo "ERROR: rogue.sh is still running."
    exit 1
fi

python3 - << 'EOF'
with open("/etc/supervisor/conf.d/supervisord.conf", "r") as f:
    lines = f.readlines()

output = []
skip = False
for line in lines:
    if line.strip() == "[program:rogue-restarter]":
        skip = True
    elif line.strip().startswith("[") and skip:
        skip = False
    if not skip:
        output.append(line)

with open("/etc/supervisor/conf.d/supervisord.conf", "w") as f:
    f.writelines(output)
EOF

supervisorctl reread
supervisorctl update


chmod +x /usr/bin/redis-server


python3 - << 'EOF'
with open("/etc/redis/custom.conf", "r") as f:
    lines = f.readlines()

with open("/etc/redis/custom.conf", "w") as f:
    for line in lines:
        if not line.strip().startswith("requirepass"):
            f.write(line)
EOF

if grep -q '^requirepass' /etc/redis/custom.conf; then
    echo "ERROR: requirepass still present."
    exit 1
fi


while iptables -D INPUT -p tcp --dport 6379 -j DROP 2>/dev/null; do :; done

if iptables -L INPUT -n | grep -q "6379"; then
    echo "ERROR: iptables rule on 6379 still present."
    exit 1
fi


rm -f /etc/nginx/conf.d/metrics.conf

python3 - << 'EOF'
with open("/etc/nginx/sites-available/default", "r") as f:
    content = f.read()

content = content.replace("proxy_pass http://127.0.0.1:8082;",
                           "proxy_pass http://127.0.0.1:8080;")

with open("/etc/nginx/sites-available/default", "w") as f:
    f.write(content)
EOF

nginx -t


python3 - << 'EOF'
with open("/etc/supervisor/conf.d/supervisord.conf", "r") as f:
    content = f.read()

content = content.replace('environment=PORT="8081"', 'environment=PORT="8080"')

with open("/etc/supervisor/conf.d/supervisord.conf", "w") as f:
    f.write(content)
EOF

supervisorctl reread
supervisorctl update


supervisorctl restart redis
supervisorctl restart nginx
sleep 2
supervisorctl restart api
sleep 3

echo ""
supervisorctl status

echo ""
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost)
if [ "$HTTP_CODE" = "200" ]; then
    BODY=$(curl -s http://localhost)
    echo "HTTP 200 — Body: $BODY"
    echo ""
else
    echo "ERROR: Expected HTTP 200, got $HTTP_CODE"
    exit 1
fi