#!/bin/bash

set -e

chmod 600 /app/.env

chmod +x /app/wrapper.sh /app/processor.py

chown worker_bot:worker_bot /app/state

sed -i 's/environment=PORT="80"/environment=PORT="8080"/' \
    /etc/supervisor/conf.d/supervisord.conf

grep 'environment=PORT' /etc/supervisor/conf.d/supervisord.conf

supervisorctl reread
supervisorctl update

rm -f /etc/nginx/conf.d/status.conf

sed -i 's|proxy_pass http://127\.0\.0\.1:8888;|proxy_pass http://127.0.0.1:8080;|' \
    /etc/nginx/sites-available/proxy.conf

sed -i '/proxy_set_header Host/a \        proxy_set_header X-Internal-Proxy "Active";' \
    /etc/nginx/sites-available/proxy.conf

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/proxy.conf /etc/nginx/sites-enabled/proxy.conf

nginx -t

supervisorctl restart nginx
supervisorctl restart data-processor

sleep 2
supervisorctl status

RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:9090)
if [ "$RESPONSE" = "200" ]; then
    BODY=$(curl -s http://localhost:9090)
    echo "HTTP 200 OK — Body: $BODY"
    echo ""
    echo "Solution applied successfully."
else
    echo "ERROR: Expected HTTP 200, got $RESPONSE"
    exit 1
fi