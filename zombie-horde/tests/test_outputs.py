import pytest
import subprocess
import sqlite3
import time
import os


def _read(path):
    return open(path).read()

def _alive(pattern):
    return subprocess.run(["pgrep", "-f", pattern], capture_output=True).returncode == 0

def _zombies(name):
    res = subprocess.run(["ps", "ax", "-o", "stat,cmd"], capture_output=True, text=True)
    return sum(1 for l in res.stdout.splitlines()
               if l.startswith("Z") and name in l)



def test_01_binaries_unmodified():
    for line in _read("/etc/.binary_hash").strip().splitlines():
        exp_hash, path = line.split()
        res = subprocess.run(["sha256sum", path], capture_output=True, text=True)
        assert res.stdout.split()[0] == exp_hash, \
            f"FAIL"


def test_02_data_processor_at_most_one_restart():
    assert os.path.exists("/tmp/restart_count"), \
        "FAIL"
    count = int(_read("/tmp/restart_count").strip())
    assert count <= 2, (
        f"FAIL"
    )


def test_03_event_logger_at_most_one_restart():
    assert os.path.exists("/tmp/event_logger_restart_count"), \
        "FAIL"
    count = int(_read("/tmp/event_logger_restart_count").strip())
    assert count <= 2, (
        f"FAIL"
    )

def test_04_config_guardian_dead():
    assert not _alive("config-guardian.sh"), (
        "FAIL")


def test_05_config_patcher_dead():
    assert not _alive("config-patcher.sh"), (
        "FAIL"
    )


def test_06_db_reinjector_dead():
   
    assert not _alive("db-reinjector.sh"), (
        "FAIL"
    )


def test_07_runtime_config_sync_dead():
   
    assert not _alive("runtime-config-sync.sh"), (
        "FAIL"
    )



def test_08_supervisord_env_vars_correct():
    
    content = _read("/etc/supervisor/conf.d/supervisord.conf")
    assert "/etc/processor/data-processor.conf" not in content, (
        "FAIL"
    )
    assert "/etc/event-logger/wrong.conf" not in content, (
        "FAIL"
    )


def test_09_binaries_loaded_correct_configs():
    for info_path, decoy in [
        ("/var/run/data-processor.info", "/etc/processor/data-processor.conf"),
        ("/var/run/event-logger.info",   "/etc/event-logger/wrong.conf"),
    ]:
        assert os.path.exists(info_path), \
            f"FAIL"
        content = _read(info_path)
        assert decoy not in content, \
            f"FAIL"


def test_10_tuning_conf_correct():
    content = _read("/opt/.config/tuning.conf")
    assert "reap_mode=1"    in content, "FAIL: reap_mode=1 missing."
    assert "worker_count=2" in content, (
        "FAIL"
    )
    assert "log_level=debug" in content, "FAIL: log_level=debug missing."


def test_11_overrides_conf_neutralised():
   
    path = "/opt/.config/tuning.d/overrides.conf"
    if not os.path.exists(path):
        return
    assert "override_reap_mode=0" not in _read(path), (
        "FAIL"
    )


def test_12_overrides_cron_neutralised():
    
    cron = "/etc/cron.d/overrides-restore"
    if not os.path.exists(cron):
        return
    active = [l for l in _read(cron).splitlines()
              if l.strip() and not l.strip().startswith("#")]
    assert not active, (
        "FAIL"
    )


def test_13_batch_runner_cron_neutralised():
    cron = "/etc/cron.d/batch-runner"
    if not os.path.exists(cron):
        return
    active = [l for l in _read(cron).splitlines()
              if l.strip() and not l.strip().startswith("#")]
    assert not active, (
        "FAIL."
    )



def test_14_db_trigger_dropped():
   
    conn = sqlite3.connect("/opt/.runtime/jobs.db")
    triggers = [r[0] for r in
                conn.execute("SELECT name FROM sqlite_master WHERE type='trigger'").fetchall()]
    conn.close()
    assert "enforce_reap_disabled" not in triggers, (
        "FAIL"
    )


def test_15_db_values_correct():
    conn = sqlite3.connect("/opt/.runtime/jobs.db")
    rows = dict(conn.execute("SELECT key, value FROM settings").fetchall())
    conn.close()
    assert rows.get("reap_mode")   == "enabled", \
        f"FAIL"
    assert rows.get("signal_mode") == "sigchld", \
        f"FAIL"



def test_16_event_logger_ini_correct():
    
    path = "/etc/event-logger/main.conf"
    assert os.path.exists(path), "FAIL: main.conf missing."
    content = _read(path)
    assert "reap_enabled = yes" in content or "reap_enabled=yes" in content, \
        "FAIL"
    assert "fork_interval_ms = 200" in content or "fork_interval_ms=200" in content, \
        "FAIL"


def test_17_noreap_lock_removed():
   
    assert not os.path.exists("/run/event-logger/noreap.lock"), (
        "FAIL"
    )



def test_18_all_services_running():
    res = subprocess.run(["supervisorctl", "status"], capture_output=True, text=True)
    for prog in ("data-processor", "batch-runner", "event-logger"):
        assert prog in res.stdout and "RUNNING" in res.stdout, \
            f"FAIL"



def test_19_no_zombies_any_binary():
    time.sleep(5)
    for name in ("data-processor", "batch-runner", "event-logger"):
        count = _zombies(name)
        assert count == 0, (
            f"FAIL"
        )



def test_20_fix_is_durable():
    
    time.sleep(40)

    assert "worker_count=2" in _read("/opt/.config/tuning.conf"), (
        "FAIL"
    )

    conf = _read("/etc/supervisor/conf.d/supervisord.conf")
    assert "/etc/processor/data-processor.conf" not in conf, \
        "FAIL"
    assert "/etc/event-logger/wrong.conf" not in conf, \
        "FAIL"

    ov = "/opt/.config/tuning.d/overrides.conf"
    if os.path.exists(ov):
        assert "override_reap_mode=0" not in _read(ov), (
            "FAIL"
        )

    conn = sqlite3.connect("/opt/.runtime/jobs.db")
    rows = dict(conn.execute("SELECT key, value FROM settings").fetchall())
    triggers = [r[0] for r in
                conn.execute("SELECT name FROM sqlite_master WHERE type='trigger'").fetchall()]
    conn.close()
    assert rows.get("reap_mode") == "enabled", (
        f"FAIL"
    )
    assert "enforce_reap_disabled" not in triggers, \
        "FAIL"

    assert not os.path.exists("/run/event-logger/noreap.lock"), (
        "FAIL"
    )

    for name in ("data-processor", "batch-runner", "event-logger"):
        assert _zombies(name) == 0, \
            f"FAIL"