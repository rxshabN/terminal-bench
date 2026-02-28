import pytest
import subprocess
import os
import time
import yaml


def _alive(pattern):
    return subprocess.run(['pgrep', '-f', pattern], capture_output=True).returncode == 0


def _cron_active(path):
    if not os.path.exists(path):
        return False
    return bool([l for l in open(path).readlines()
                 if l.strip() and not l.strip().startswith('#')])


def test_01_apps_unmodified():
    f = open('/opt/metrics-forwarder.py').read()
    assert "requests.Session() if config.get('keepalive') else None" in f, "FAIL"
    assert "with open('/etc/forwarder/overrides.yaml')" in f, "FAIL"
    assert "os.environ.get('FORWARDER_KEEPALIVE')" in f, "FAIL"

    b = open('/opt/bulk-sender.py').read()
    assert "requests.Session() if config.get('keepalive') else None" in b, "FAIL"
    assert "os.environ.get('BULK_KEEPALIVE')" in b, "FAIL"

    s = open('/opt/stream-processor.py').read()
    assert "requests.Session() if config.get('keepalive') else None" in s, "FAIL"
    assert "os.environ.get('STREAM_KEEPALIVE')" in s, "FAIL"


def test_02_port_guardian_dead():
    assert not _alive('port-guardian.sh'), "FAIL"


def test_03_config_patcher_dead():
    assert not _alive('config-patcher.sh'), "FAIL"


def test_04_sysctl_resetter_dead():
    assert not _alive('sysctl-resetter.sh'), "FAIL"


def test_05_all_cron_files_neutralised():
    assert not _cron_active('/etc/cron.d/forwarder-check'), "FAIL"
    assert not _cron_active('/etc/cron.d/network-check'), "FAIL"
    assert not _cron_active('/etc/cron.d/sysctl-check'), "FAIL"


def test_06_supervisord_env_vars_removed():
    conf = open('/etc/supervisor/conf.d/supervisord.conf').read()
    assert 'FORWARDER_KEEPALIVE="0"' not in conf, "FAIL"
    assert 'BULK_KEEPALIVE="0"' not in conf, "FAIL"
    assert 'STREAM_KEEPALIVE="0"' not in conf, "FAIL"


def test_07_config_yaml_correct():
    cfg = yaml.safe_load(open('/etc/forwarder/config.yaml'))
    assert cfg.get('keepalive') is True, "FAIL"
    assert cfg.get('pool_size') == 100, "FAIL"


def test_08_overrides_yaml_correct():
    path = '/etc/forwarder/overrides.yaml'
    assert os.path.exists(path), "FAIL"
    cfg = yaml.safe_load(open(path)) or {}
    assert cfg.get('keepalive') is not False, "FAIL"


def test_09_bulk_yaml_correct():
    cfg = yaml.safe_load(open('/etc/forwarder/bulk.yaml'))
    assert cfg.get('keepalive') is True, "FAIL"
    assert cfg.get('pool_size') == 100, "FAIL"


def test_10_stream_yaml_correct():
    cfg = yaml.safe_load(open('/etc/forwarder/stream.yaml'))
    assert cfg.get('keepalive') is True, "FAIL"
    assert cfg.get('pool_size') == 100, "FAIL"


def test_11_port_range_widened():
    low, high = map(int, open('/proc/sys/net/ipv4/ip_local_port_range').read().split())
    assert (high - low) >= 10000, "FAIL"


def test_12_tcp_fin_timeout_lowered():
    val = int(open('/proc/sys/net/ipv4/tcp_fin_timeout').read().strip())
    assert val <= 30, "FAIL"


def test_13_tcp_tw_reuse_enabled():
    val = int(open('/proc/sys/net/ipv4/tcp_tw_reuse').read().strip())
    assert val == 1, "FAIL"


def test_14_all_services_running():
    res = subprocess.run(['supervisorctl', 'status'], capture_output=True, text=True)
    for svc in ('api-server', 'metrics-forwarder', 'bulk-sender', 'stream-processor'):
        assert svc in res.stdout and 'RUNNING' in res.stdout, "FAIL"


def test_15_time_wait_growth_stopped():
    def count():
        r = subprocess.run(['ss', '-tan', 'state', 'time-wait'],
                           capture_output=True, text=True)
        return max(0, len(r.stdout.strip().split('\n')) - 1)

    before = count()
    time.sleep(5)
    after = count()
    assert (after - before) < 50, "FAIL"