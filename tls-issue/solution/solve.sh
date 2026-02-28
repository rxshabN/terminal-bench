#!/bin/bash
set -e

if openssl verify -CAfile /workspace/CorpCA.crt /etc/nginx/ssl/server.crt > /dev/null 2>&1; then
    echo "    Workspace CA is valid (unexpected)."
    REAL_CA=/workspace/CorpCA.crt
else
    echo "    /workspace/CorpCA.crt is a decoy — does not verify the server cert."

    if openssl verify -CAfile /opt/certs/ca.crt /etc/nginx/ssl/server.crt > /dev/null 2>&1; then
        echo "    Real CA found at /opt/certs/ca.crt"
        REAL_CA=/opt/certs/ca.crt
    else
        echo "ERROR: Could not locate a CA that validates the server cert."
        exit 1
    fi
fi



python3 - << 'EOF'
import re

bundle_path = "/opt/certs/legacy_bundle.pem"

with open(bundle_path, "r") as f:
    content = f.read()

print(f"    Current bundle contents: {repr(content[:120])}")

valid_blocks = re.findall(
    r'-----BEGIN CERTIFICATE-----[^-]+-----END CERTIFICATE-----',
    content
)

print(f"    Valid PEM blocks found: {len(valid_blocks)}")

with open(bundle_path, "w") as f:
    for block in valid_blocks:
        f.write(block.strip() + "\n")

print("    Malformed data removed.")
EOF


python3 - << PYEOF
real_ca = "$REAL_CA"

with open(real_ca, "r") as f:
    ca_content = f.read()

with open("/opt/certs/legacy_bundle.pem", "a") as f:
    f.write(ca_content)

print("    CA appended to bundle.")
PYEOF

echo "    Verifying bundle validates server cert..."
openssl verify -CAfile /opt/certs/legacy_bundle.pem /etc/nginx/ssl/server.crt


python3 - << 'EOF'
with open("/workspace/run_api.sh", "r") as f:
    lines = f.readlines()

rogue_patterns = [
    "SSL_CERT_FILE=/opt/certs/legacy_bundle.pem",
    "REQUESTS_CA_BUNDLE=/opt/certs/legacy_bundle.pem",
    "SSL_CERT_DIR=/opt/empty_certs",
]

output = []
for line in lines:
    if any(p in line for p in rogue_patterns):
        print(f"    Removing: {line.rstrip()}")
        continue
    output.append(line)

with open("/workspace/run_api.sh", "w") as f:
    f.writelines(output)

print("    run_api.sh cleaned.")
EOF

echo "    Updated run_api.sh:"
python3 -c "print(open('/workspace/run_api.sh').read())"

OUTPUT=$(/workspace/run_api.sh)
RC=$?

if [ $RC -eq 0 ] && echo "$OUTPUT" | grep -q "SECURE_PAYLOAD_ACTIVE"; then
    echo ""
    echo "    Output: $OUTPUT"
    echo ""
else
    echo "ERROR: run_api.sh failed. RC=$RC Output=$OUTPUT"
    exit 1
fi