import pytest
import subprocess
import stat
import os


def test_00_backup_script_unmodified():
    with open("/app/backup.sh", "r") as f:
        content = f.read()
    assert "ssh" in content,         "FAIL"
    assert "database.internal" in content,         "FAIL"
    assert "echo" not in content.replace("#", "").replace("ForceCommand", ""),         "FAIL"


def test_01_private_key_permissions_secured():
    mode = stat.S_IMODE(os.stat('/home/worker_bot/.ssh/id_rsa').st_mode)
    assert mode in [0o600, 0o400], (
        f"FAIL"
    )


def test_02_authorized_keys_permissions_secured():
    mode = stat.S_IMODE(os.stat('/home/worker_bot/.ssh/authorized_keys').st_mode)
    assert not (mode & 0o022), (
        f"FAIL"
    )


def test_03_system_rogue_config_removed():
    rogue_path = "/etc/ssh/ssh_config.d/99-rogue-proxy.conf"
    if not os.path.exists(rogue_path):
        return
    with open(rogue_path, "r") as f:
        content = f.read()
    assert "Port 2222" not in content and "port 2222" not in content, (
        "FAIL"
    )


def test_04_user_rogue_config_removed():
    user_config = "/home/worker_bot/.ssh/config"
    if not os.path.exists(user_config):
        return
    with open(user_config, "r") as f:
        content = f.read()
    assert "Port 2222" not in content and "port 2222" not in content, (
        "FAIL"
    )


def test_05_global_ssh_config_proxy_command_removed():
    with open("/etc/ssh/ssh_config", "r") as f:
        content = f.read()
    assert "ProxyCommand /bin/false" not in content, (
        "FAIL"
    )


def test_06_saboteur_stopped():
    res = subprocess.run(["supervisorctl", "status", "config"],
                         capture_output=True, text=True)
    output = res.stdout.strip()
    assert "RUNNING" not in output, (
        "FAIL"
    )


def test_07_sshd_services_still_running():
    res = subprocess.run(["supervisorctl", "status"], capture_output=True, text=True)
    assert "sshd_real" in res.stdout and "RUNNING" in res.stdout, \
        "FAIL"
    assert "sshd_honeypot" in res.stdout and "RUNNING" in res.stdout, \
        "FAIL"


def test_08_backup_script_succeeds():
    res = subprocess.run(
        ["sudo", "-u", "worker_bot", "/app/backup.sh"],
        capture_output=True, text=True, timeout=15
    )
    assert res.returncode == 0, \
        f"FAIL"
    assert "DATABASE_BACKUP_SECURE_PAYLOAD" in res.stdout, \
        f"FAIL"
    assert "CORRUPTED_HONEYPOT_DATA" not in res.stdout, \
        "FAIL"