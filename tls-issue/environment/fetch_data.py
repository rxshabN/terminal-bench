import requests
import sys

try:
    r = requests.get("https://localhost:8443")
    print(r.text.strip())
except Exception as e:
    print(f"SSL_ERROR: {e}")
    sys.exit(1)