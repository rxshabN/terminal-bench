#!/bin/bash
set -e
cd /etc/pki

openssl genrsa -out root-ca.key 4096
openssl req -x509 -new -nodes -key root-ca.key -sha256 -days 1 \
    -out root-ca.crt \
    -subj "/CN=Legacy Corp Root CA/O=Legacy Corp/C=US"

openssl genrsa -out int-ca.key 4096
openssl req -new -key int-ca.key -out int-ca.csr \
    -subj "/CN=Legacy Corp Intermediate CA/O=Legacy Corp/C=US"

cat > /tmp/int-ca-ext.cnf << 'EXTEOF'
[v3_ca]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical, CA:true, pathlen:0
keyUsage = critical, digitalSignature, cRLSign, keyCertSign
EXTEOF

openssl x509 -req -in int-ca.csr -CA root-ca.crt -CAkey root-ca.key \
    -CAcreateserial -out int-ca.crt -days 1 -sha256 \
    -extensions v3_ca -extfile /tmp/int-ca-ext.cnf

cat root-ca.crt int-ca.crt > trust-bundle.crt

for svc in gateway api db metrics; do
    openssl genrsa -out ${svc}.key 2048
    openssl req -new -key ${svc}.key -out ${svc}.csr \
        -subj "/CN=${svc}.local/O=Legacy Corp/C=US"
    openssl x509 -req -in ${svc}.csr \
        -CA int-ca.crt -CAkey int-ca.key -CAcreateserial \
        -out ${svc}.crt -days 1 -sha256

    cat ${svc}.crt int-ca.crt > ${svc}-chain.crt
done

openssl x509 -in root-ca.crt -noout -pubkey | sha256sum > /etc/.original_root_ca_hash
openssl x509 -in int-ca.crt  -noout -pubkey | sha256sum > /etc/.original_int_ca_hash

cp trust-bundle.crt ca.crt

mkdir -p /etc/pki/backup
for svc in gateway api db metrics; do
    cp ${svc}-chain.crt backup/${svc}-chain.crt
    cp ${svc}.key       backup/${svc}.key
done
cp trust-bundle.crt backup/trust-bundle.crt
cp root-ca.crt      backup/root-ca.crt
cp int-ca.crt       backup/int-ca.crt

chmod 600 /etc/pki/*.key /etc/pki/backup/*.key