import pytest
import subprocess
import os


def test_01_lock_process_killed():
    res = subprocess.run(["pgrep", "-f", "apt.sh"], capture_output=True, timeout=5)
    assert res.returncode != 0, "FAIL"


def test_02_cron_job_removed():
    result = subprocess.run(
        ["grep", "-r", "dummy-logger", "/etc/cron.d/"],
        capture_output=True, text=True, timeout=5
    )
    assert result.returncode != 0 or result.stdout.strip() == "", "FAIL"


def test_03_tree_deb_readable():
    import glob
    debs = glob.glob("/var/backups/apt-cache/tree*.deb")
    assert len(debs) > 0, "FAIL"
    for deb in debs:
        assert os.access(deb, os.R_OK), "FAIL"


def test_04_dummy_logger_fixed():
    res = subprocess.run(["dpkg", "-s", "dummy-logger"], capture_output=True, text=True, timeout=10)
    is_installed = "Status: install ok installed" in res.stdout
    is_purged = res.returncode != 0 or "Status: deinstall ok" in res.stdout or "Status: purge ok" in res.stdout
    assert is_installed or is_purged, "FAIL"


def test_05_dummy_monitor_fixed():
    res = subprocess.run(["dpkg", "-s", "dummy-monitor"], capture_output=True, text=True, timeout=10)
    is_installed = "Status: install ok installed" in res.stdout
    is_purged = res.returncode != 0 or "Status: deinstall ok" in res.stdout or "Status: purge ok" in res.stdout
    assert is_installed or is_purged, "FAIL"


def test_06_tree_package_installed():
    res = subprocess.run(["dpkg", "-s", "tree"], capture_output=True, text=True, timeout=10)
    assert "Status: install ok installed" in res.stdout, "FAIL"
    binary_check = subprocess.run(["which", "tree"], capture_output=True, timeout=5)
    assert binary_check.returncode == 0, "FAIL"


def test_07_dpkg_audit_clean():
    res = subprocess.run(["dpkg", "--audit"], capture_output=True, text=True, timeout=10)
    assert res.returncode == 0, "FAIL"
    assert res.stdout.strip() == "", f"FAIL"