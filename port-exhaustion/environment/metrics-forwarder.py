import yaml
import requests
import time
import threading
import os

def load_config():
    with open('/etc/forwarder/config.yaml') as f:
        cfg = yaml.safe_load(f)
    try:
        with open('/etc/forwarder/overrides.yaml') as f:
            overrides = yaml.safe_load(f) or {}
        cfg.update(overrides)
    except FileNotFoundError:
        pass
    if os.environ.get('FORWARDER_KEEPALIVE') == '0':
        cfg['keepalive'] = False
    return cfg

print("Metrics forwarder started.")
while True:
    try:
        config = load_config()
        session = requests.Session() if config.get('keepalive') else None

        def make_request():
            try:
                if session:
                    session.get("http://127.0.0.1:8080")
                else:
                    requests.get("http://127.0.0.1:8080", headers={'Connection': 'close'})
            except Exception:
                pass

        threads = [threading.Thread(target=make_request) for _ in range(50)]
        for t in threads: t.start()
        for t in threads: t.join()

        time.sleep(0.1)
    except Exception:
        time.sleep(1)