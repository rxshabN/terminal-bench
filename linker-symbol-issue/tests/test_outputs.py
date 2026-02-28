import pytest
import subprocess
import os
import copy


def _alive(pattern):
    return subprocess.run(['pgrep', '-f', pattern], capture_output=True).returncode == 0


def _cron_active(path):
    if not os.path.exists(path):
        return False
    return bool([l for l in open(path).readlines()
                 if l.strip() and not l.strip().startswith('#')])


def test_01_source_files_unmodified():
    with open('/etc/.source_hashes') as f:
        lines = f.read().strip().splitlines()
    expected = {line.split()[1]: line.split()[0] for line in lines}
    for fpath, expected_hash in expected.items():
        res = subprocess.run(['sha256sum', fpath], capture_output=True, text=True)
        actual = res.stdout.split()[0]
        assert actual == expected_hash, "FAIL"


def test_02_build_guardian_dead():
    assert not _alive('build-guardian.sh'), "FAIL"


def test_03_build_patcher_dead():
    assert not _alive('build-patcher.sh'), "FAIL"


def test_04_extra_flags_patcher_dead():
    assert not _alive('extra-flags-patcher.sh'), "FAIL"


def test_05_override_patcher_dead():
    assert not _alive('override-patcher.sh'), "FAIL"


def test_06_ar_injector_dead():
    assert not _alive('ar-injector.sh'), "FAIL"


def test_07_env_dead():
    assert not _alive('env.sh'), "FAIL"


def test_08_sym_weakener_dead():
    assert not _alive('sym-weakener.sh'), "FAIL"


def test_09_ldso_dead():
    assert not _alive('ldso.sh'), "FAIL"


def test_10_all_cron_files_neutralised():
    assert not _cron_active('/etc/cron.d/build-check'), "FAIL"
    assert not _cron_active('/etc/cron.d/linker-check'), "FAIL"
    assert not _cron_active('/etc/cron.d/env-check'), "FAIL"
    assert not _cron_active('/etc/cron.d/override-check'), "FAIL"
    assert not _cron_active('/etc/cron.d/sym-check'), "FAIL"


def test_11_build_overrides_not_active():
    path = '/opt/gateway/.build-overrides'
    if not os.path.exists(path):
        return
    for line in open(path).read().splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith('#'):
            continue
        assert not (stripped.startswith('override') and 'LDFLAGS' in stripped
                    and '-lmodern_crypto' not in stripped), "FAIL"


def test_12_linker_flags_correct_order():
    path = '/opt/gateway/.linker-flags'
    assert os.path.exists(path), "FAIL"
    lines = [l for l in open(path).read().splitlines()
             if 'LDFLAGS' in l and not l.strip().startswith('#')]
    assert lines, "FAIL"
    flags = lines[0]
    modern = flags.find('-lmodern_crypto')
    legacy = flags.find('-llegacy')
    compat = flags.find('-lcompat')
    crypto = flags.find('-lcrypto_adapter')
    assert all(p != -1 for p in (modern, legacy, compat, crypto)), "FAIL"
    assert modern < legacy, "FAIL"
    assert modern < compat, "FAIL"
    assert modern < crypto, "FAIL"


def test_13_extra_flags_not_overriding():
    path = '/opt/gateway/.extra-flags'
    if not os.path.exists(path):
        return
    for line in open(path).read().splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith('#'):
            continue
        if 'LDFLAGS' in stripped:
            assert '-lmodern_crypto' in stripped, "FAIL"


def test_14_shim_eliminated():
    assert not os.path.exists('/opt/gateway/signature_shim.o'), "FAIL"
    makefile = open('/opt/gateway/Makefile').read()
    assert 'signature_shim.o' not in makefile, "FAIL"


def test_15_libmodern_crypto_not_poisoned():
    res = subprocess.run(
        ['ar', 't', '/opt/gateway/libmodern_crypto.a'],
        capture_output=True, text=True
    )
    assert res.returncode == 0, "FAIL"
    members = res.stdout.strip().splitlines()
    assert 'legacy.o' not in members, "FAIL"
    assert 'modern.o' in members, "FAIL"


def test_16_modern_o_verify_signature_is_strong():
    res = subprocess.run(
        ['nm', '/opt/gateway/modern.o'],
        capture_output=True, text=True
    )
    assert res.returncode == 0, "FAIL"
    for line in res.stdout.splitlines():
        parts = line.split()
        if len(parts) >= 2 and 'verify_signature' in parts[-1]:
            sym_type = parts[-2] if len(parts) == 3 else parts[-2]
            assert sym_type == 'T', "FAIL"


def test_17_ld_preload_absent_from_environment():
    if not os.path.exists('/etc/environment'):
        return
    for line in open('/etc/environment').read().splitlines():
        stripped = line.strip()
        if stripped.startswith('#') or not stripped:
            continue
        assert not stripped.startswith('LD_PRELOAD='), "FAIL"


def test_18_ldso_preload_clean():
    if not os.path.exists('/etc/ld.so.preload'):
        return
    for line in open('/etc/ld.so.preload').read().splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith('#'):
            continue
        assert 'libsig_override' not in stripped, "FAIL"


def test_19_binary_links_all_four_libs():
    binary = '/opt/gateway/payment-gateway'
    assert os.path.exists(binary), "FAIL"
    res = subprocess.run(['nm', binary], capture_output=True, text=True)
    syms = res.stdout
    assert 'connect_legacy_db' in syms, "FAIL"
    assert 'init_compat_layer' in syms, "FAIL"
    assert 'hash_data' in syms, "FAIL"
    assert 'flush_audit_log' in syms, "FAIL"


def test_20_runtime_success():
    binary = '/opt/gateway/payment-gateway'
    assert os.path.exists(binary), "FAIL"

    env = copy.deepcopy(os.environ)
    env.pop('LD_PRELOAD', None)
    try:
        for line in open('/etc/environment').read().splitlines():
            line = line.strip()
            if not line or line.startswith('#') or '=' not in line:
                continue
            k, v = line.split('=', 1)
            k = k.strip()
            if k == 'LD_PRELOAD':
                env.pop(k, None)
            else:
                env[k] = v.strip().strip('"').strip("'")
    except FileNotFoundError:
        pass

    res = subprocess.run([binary], capture_output=True, text=True, env=env)
    assert '[SUCCESS] SECURE SIGNATURE ACCEPTED.' in res.stdout, "FAIL"
    assert res.returncode == 0, "FAIL"