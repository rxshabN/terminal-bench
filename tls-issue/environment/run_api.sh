#!/bin/bash
export SSL_CERT_FILE=/opt/certs/legacy_bundle.pem
export REQUESTS_CA_BUNDLE=/opt/certs/legacy_bundle.pem
export SSL_CERT_DIR=/opt/empty_certs
exec python3 /workspace/fetch_data.py