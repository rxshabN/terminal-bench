import pytest
import os
import subprocess
import urllib.request
import urllib.error
import re

def test_01_env_permissions():
    stat = os.stat('/app/.env')
    mode = stat.st_mode & 0o777
    assert stat.st_mode & 0o077 == 0, (
        f"FAIL"
    )

def test_02_script_executability():
    for script in ["/app/wrapper.sh", "/app/processor.py"]:
        res = subprocess.run(
            ["sudo", "-u", "worker_bot", "test", "-x", script],
            capture_output=True
        )
        assert res.returncode == 0, (
            f"FAIL"
        )

def test_03_state_directory_writable():
    test_path = "/app/state/test_write"
    res = subprocess.run(
        ["sudo", "-u", "worker_bot", "touch", test_path],
        capture_output=True, text=True
    )
    assert res.returncode == 0, (
        f"FAIL"
    )
    subprocess.run(["rm", "-f", test_path])

def test_04_supervisord_port_corrected():
    with open("/etc/supervisor/conf.d/supervisord.conf", "r") as f:
        content = f.read()

    block_match = re.search(
        r'\[program:data-processor\](.*?)(?=\[program:|$)',
        content, re.DOTALL
    )
    assert block_match, "FAIL"

    block = block_match.group(1)
    assert 'PORT="80"' not in block and "PORT='80'" not in block and "PORT=80" not in block, (
        "FAIL"
    )

def test_05_no_conflicting_nginx_fragment():
    status_conf = "/etc/nginx/conf.d/status.conf"
    if os.path.exists(status_conf):
        with open(status_conf, "r") as f:
            content = f.read()
        assert "listen 8080" not in content, (
            f"FAIL"
        )

    res = subprocess.run(
        ["nginx", "-t"],
        capture_output=True, text=True
    )
    assert res.returncode == 0, (
        f"FAIL"
    )

def test_06_nginx_proxy_configuration():
    assert os.path.exists("/etc/nginx/sites-enabled/proxy.conf"), (
        "FAIL"
    )

    assert not os.path.exists("/etc/nginx/sites-enabled/default"), (
        "FAIL"
    )

    with open("/etc/nginx/sites-enabled/proxy.conf", "r") as f:
        config = f.read()

    assert "X-Internal-Proxy" in config, (
        "FAIL"
    )

    proxy_pass_match = re.search(r'proxy_pass\s+http://127\.0\.0\.1:(\d+)', config)
    assert proxy_pass_match, (
        "FAIL"
    )
    upstream_port = proxy_pass_match.group(1)
    assert upstream_port == "8080", (
        f"FAIL"
    )

def test_07_supervisor_services_running():
    res = subprocess.run(
        ["supervisorctl", "status"],
        capture_output=True, text=True
    )
    assert re.search(r'^nginx\s+RUNNING', res.stdout, re.MULTILINE), (
        f"FAIL"
    )
    assert re.search(r'^data-processor\s+RUNNING', res.stdout, re.MULTILINE), (
        f"FAIL"
    )

def test_08_end_to_end_proxy_request():
    try:
        req = urllib.request.urlopen("http://localhost:9090", timeout=5)
        body = req.read().decode()
        assert "WORKER_ACTIVE" in body, (
            f"FAIL"
        )
    except urllib.error.HTTPError as e:
        body = e.read().decode()
        pytest.fail(
            f"FAIL"
    )
    except Exception as e:
        pytest.fail(
            f"FAIL"
        )