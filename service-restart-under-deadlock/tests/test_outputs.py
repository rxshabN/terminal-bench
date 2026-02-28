import pytest
import subprocess
import urllib.request
import urllib.error
import re


def test_01_redis_binary_executable():
    res = subprocess.run(["test", "-x", "/usr/bin/redis-server"], timeout=5)
    assert res.returncode == 0, "FAIL"


def test_02_rogue_removed_from_supervisor():
    res = subprocess.run(["supervisorctl", "status"], capture_output=True, text=True, timeout=10)
    assert not re.search(r'^rogue-restarter\s+RUNNING', res.stdout, re.MULTILINE), "FAIL"


def test_03_rogue_process_not_running():
    res = subprocess.run(["pgrep", "-f", "rogue.sh"], capture_output=True, timeout=5)
    assert res.returncode != 0, "FAIL"


def test_04_cron_saboteur_removed():
    res = subprocess.run(
        ["grep", "-r", "6379", "/etc/cron.d/", "/etc/cron.daily/", "/var/spool/cron/"],
        capture_output=True, text=True, timeout=5
    )
    assert res.returncode != 0 or res.stdout.strip() == "", "FAIL"


def test_05_iptables_not_blocking_redis():
    res = subprocess.run(
        ["iptables", "-L", "INPUT", "-n"],
        capture_output=True, text=True, timeout=5
    )
    assert "6379" not in res.stdout, "FAIL"


def test_06_redis_no_auth_required():
    res = subprocess.run(["redis-cli", "ping"], capture_output=True, text=True, timeout=5)
    assert "PONG" in res.stdout, "FAIL"


def test_07_nginx_config_valid():
    res = subprocess.run(["nginx", "-t"], capture_output=True, text=True, timeout=10)
    assert res.returncode == 0, "FAIL"


def test_08_api_port_aligned_with_nginx():
    with open("/etc/supervisor/conf.d/supervisord.conf", "r") as f:
        supervisor_conf = f.read()

    with open("/etc/nginx/sites-available/default", "r") as f:
        nginx_conf = f.read()

    supervisor_port_match = re.search(r'environment=.*PORT="?(\d+)"?', supervisor_conf)
    nginx_port_match = re.search(r'proxy_pass\s+http://127\.0\.0\.1:(\d+)', nginx_conf)

    assert nginx_port_match, "FAIL: no proxy_pass found in nginx config"

    nginx_port = nginx_port_match.group(1)

    if supervisor_port_match:
        supervisor_port = supervisor_port_match.group(1)
        assert supervisor_port == nginx_port, f"FAIL: supervisor PORT={supervisor_port} != nginx proxy_pass port {nginx_port}"

    assert nginx_port == "8080", f"FAIL: proxy_pass targets port {nginx_port}, expected 8080"


def test_09_core_services_running():
    res = subprocess.run(["supervisorctl", "status"], capture_output=True, text=True, timeout=10)
    assert re.search(r'^nginx\s+RUNNING', res.stdout, re.MULTILINE), "FAIL"
    assert re.search(r'^redis\s+RUNNING', res.stdout, re.MULTILINE), "FAIL"
    assert re.search(r'^api\s+RUNNING', res.stdout, re.MULTILINE), "FAIL"


def test_10_end_to_end_request():
    try:
        req = urllib.request.urlopen("http://localhost", timeout=5)
        body = req.read().decode()
        assert "API_ACTIVE" in body, "FAIL"
    except urllib.error.HTTPError as e:
        pytest.fail(f"FAIL: HTTP {e.code}")
    except Exception as e:
        pytest.fail(f"FAIL: {e}")