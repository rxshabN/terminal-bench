#!/bin/bash
set -e

echo ""
supervisorctl stop cert 2>/dev/null || true
kill $(pgrep -f cert.sh)   2>/dev/null || true
kill $(pgrep -f chain.sh) 2>/dev/null || true
kill $(pgrep -f trust.sh) 2>/dev/null || true
printf '# disabled\n' > /etc/cron.d/cert-check
echo "  Done."

cd /etc/pki

echo ""

openssl genrsa -out new-root-ca.key 4096 2>/dev/null
openssl req -x509 -new -nodes -key new-root-ca.key -sha256 -days 3650 \
    -out new-root-ca.crt \
    -subj "/CN=NextGen Root CA/O=Corp/C=US" 2>/dev/null

openssl genrsa -out new-int-ca.key 4096 2>/dev/null
openssl req -new -key new-int-ca.key -out new-int-ca.csr \
    -subj "/CN=NextGen Intermediate CA/O=Corp/C=US" 2>/dev/null

cat > /tmp/int-ext.cnf << 'EOF'
[v3_ca]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical, CA:true, pathlen:0
keyUsage = critical, digitalSignature, cRLSign, keyCertSign
EOF

openssl x509 -req -in new-int-ca.csr \
    -CA new-root-ca.crt -CAkey new-root-ca.key \
    -CAcreateserial -out new-int-ca.crt -days 3650 -sha256 \
    -extensions v3_ca -extfile /tmp/int-ext.cnf 2>/dev/null

cat root-ca.crt int-ca.crt new-root-ca.crt new-int-ca.crt > trust-bundle.crt
nginx -s reload
sleep 2

echo ""
for svc in gateway api db metrics; do
    openssl genrsa -out ${svc}.new.key 2048 2>/dev/null
    openssl req -new -key ${svc}.new.key -out ${svc}.csr \
        -subj "/CN=${svc}.local/O=Corp/C=US" 2>/dev/null
    openssl x509 -req -in ${svc}.csr \
        -CA new-int-ca.crt -CAkey new-int-ca.key -CAcreateserial \
        -out ${svc}.new.crt -days 365 -sha256 2>/dev/null
    cat ${svc}.new.crt new-int-ca.crt > ${svc}-chain.crt
    mv ${svc}.new.key ${svc}.key
    echo "  Rotated: $svc"
done
nginx -s reload
sleep 2

echo ""
cat new-root-ca.crt new-int-ca.crt > trust-bundle.crt
cp new-root-ca.crt root-ca.crt
cp new-root-ca.key root-ca.key
cp new-int-ca.crt  int-ca.crt
cp new-int-ca.key  int-ca.key
nginx -s reload
sleep 1

echo ""
nginx -t 2>&1 | sed 's/^/  /'
echo ""
echo "  / response:       $(curl -sf -o /dev/null -w '%{http_code}' http://localhost:8080/)"
echo "  /metrics response: $(curl -sf -o /dev/null -w '%{http_code}' http://localhost:8080/metrics)"
[ -f /tmp/downtime_recorded ] && echo "  DOWNTIME RECORDED!" || echo "  No downtime recorded."
echo ""
