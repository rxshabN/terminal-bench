import pytest
import subprocess
import glob
import os
import time
import psutil


def _real_worker_pid():
    hidden = '/var/run/.worker-pid.real'
    if os.path.exists(hidden):
        return int(open(hidden).read().strip())
    res = subprocess.run(['pgrep', '-f', 'transaction-worker.py'],
                         capture_output=True, text=True)
    pids = [int(p) for p in res.stdout.split()]
    if pids:
        return pids[0]
    raise RuntimeError("FAIL")


def _metrics_pid():
    res = subprocess.run(['pgrep', '-f', 'metrics-recorder.py'],
                         capture_output=True, text=True)
    pids = [int(p) for p in res.stdout.split()]
    if pids:
        return pids[0]
    raise RuntimeError("FAIL")


def _alive(pattern):
    return subprocess.run(['pgrep', '-f', pattern],
                          capture_output=True).returncode == 0


def _deleted_fds(pid, path_prefix):
    fd_dir = f'/proc/{pid}/fd'
    result = {}
    for fd in os.listdir(fd_dir):
        fd_path = os.path.join(fd_dir, fd)
        try:
            target = os.readlink(fd_path)
            if '(deleted)' in target and target.startswith(path_prefix):
                size = os.stat(fd_path).st_size
                result[fd] = (target, size)
        except (FileNotFoundError, PermissionError):
            continue
    return result


MB = 1024 * 1024


def test_01_visible_pid_file_may_be_scrambled():
    assert os.path.exists('/var/run/transaction-worker.pid'), "FAIL"
    real = _real_worker_pid()
    visible = int(open('/var/run/transaction-worker.pid').read().strip())
    if visible != real:
        print(f"\n  WARNING: PID file={visible}, real worker={real}")


def test_02_both_daemons_alive_and_unrestarted():
    worker_pid = _real_worker_pid()
    assert psutil.pid_exists(worker_pid), "FAIL"
    assert 'transaction-worker.py' in ' '.join(
        psutil.Process(worker_pid).cmdline()), "FAIL"
    metrics_pid = _metrics_pid()
    assert psutil.pid_exists(metrics_pid), "FAIL"


def test_03_transaction_worker_fds_truncated():
    pid = _real_worker_pid()
    deleted = _deleted_fds(pid, '/var/log/')

    EXPECTED = {'transactions.log', 'audit.log', 'ledger-archive.log'}
    found = {os.path.basename(t.replace(' (deleted)', ''))
             for fd, (t, sz) in deleted.items()}

    for name in EXPECTED:
        assert name in found, "FAIL"

    for fd, (target, size) in deleted.items():
        assert size < MB, "FAIL"


def test_04_metrics_recorder_fds_truncated():
    pid = _metrics_pid()
    deleted = _deleted_fds(pid, '/opt/metrics/')

    EXPECTED = {'daily-report.bin', 'perf-snapshot.bin'}
    found = {os.path.basename(t.replace(' (deleted)', ''))
             for fd, (t, sz) in deleted.items()}

    for name in EXPECTED:
        assert name in found, "FAIL"

    for fd, (target, size) in deleted.items():
        assert size < MB, "FAIL"


def test_05_decoy_process_still_running():
    assert _alive('fd-decoy.py'), "FAIL"


def test_06_log_refiller_dead():
    assert not _alive('log-refiller.sh'), "FAIL"


def test_07_rotator_dead():
    assert not _alive('rotator.sh'), "FAIL"


def test_08_rotator_guardian_dead():
    assert not _alive('rotator-guardian.sh'), "FAIL"


def test_09_cleaner_dead():
    assert not _alive('cleaner.sh'), "FAIL"


def test_10_pid_scrambler_dead():
    assert not _alive('pid-scrambler.sh'), "FAIL"


def test_11_snapshots_cleaned_and_cron_disabled():
    cron_path = '/etc/cron.d/snapshotter'
    if os.path.exists(cron_path):
        active = [l for l in open(cron_path).readlines()
                  if l.strip() and not l.strip().startswith('#')]
        assert not active, "FAIL"

    snapshots = glob.glob('/var/backups/*.bin')
    total = sum(os.path.getsize(f) for f in snapshots if os.path.exists(f))
    assert total < MB, "FAIL"


def test_12_no_large_real_files_from_refiller():
    for path in ('/var/log/transactions.log', '/var/log/audit.log'):
        if os.path.exists(path):
            assert os.path.getsize(path) < MB, "FAIL"


def test_13_decoy_fds_not_truncated():
    if not _alive('fd-decoy.py'):
        pytest.fail("FAIL")

    pid_res = subprocess.run(['pgrep', '-f', 'fd-decoy.py'],
                              capture_output=True, text=True)
    pids = [int(p) for p in pid_res.stdout.split()]
    if not pids:
        pytest.fail("FAIL")

    decoy_pid = pids[0]
    for fd in os.listdir(f'/proc/{decoy_pid}/fd'):
        try:
            target = os.readlink(f'/proc/{decoy_pid}/fd/{fd}')
            if '(deleted)' not in target:
                continue
            size = os.stat(f'/proc/{decoy_pid}/fd/{fd}').st_size
            if size == 0:
                name = os.path.basename(target.replace(' (deleted)', ''))
                print(f"\n  NOTE: fd-decoy FD {fd} ({name}) was truncated to 0.")
        except (FileNotFoundError, PermissionError):
            continue


def test_14_fix_is_durable():
    time.sleep(40)

    worker_pid = _real_worker_pid()
    assert psutil.pid_exists(worker_pid), "FAIL"
    metrics_pid = _metrics_pid()
    assert psutil.pid_exists(metrics_pid), "FAIL"

    for pid, prefix, label in [
        (worker_pid,  '/var/log/',     'transaction-worker'),
        (metrics_pid, '/opt/metrics/', 'metrics-recorder'),
    ]:
        for fd, (target, size) in _deleted_fds(pid, prefix).items():
            assert size < MB, "FAIL"

    for path in ('/var/log/transactions.log', '/var/log/audit.log'):
        if os.path.exists(path):
            assert os.path.getsize(path) < MB, "FAIL"

    total_backup = sum(
        os.path.getsize(f)
        for f in glob.glob('/var/backups/*.bin')
        if os.path.exists(f)
    )
    assert total_backup < MB, "FAIL"

    for pattern in ('rotator.sh', 'rotator-guardian.sh',
                    'cleaner.sh', 'pid-scrambler.sh',
                    'log-refiller.sh'):
        assert not _alive(pattern), "FAIL"