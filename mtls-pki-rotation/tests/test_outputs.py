import pytest
import subprocess
import os
import re


def _openssl(args, input_file=None):
    cmd = ["openssl"] + args
    return subprocess.run(cmd, capture_output=True, text=True)


def _cert_count(path):
    if not os.path.exists(path):
        return 0
    return subprocess.run(
        f"grep -c 'BEGIN CERTIFICATE' {path}",
        shell=True, capture_output=True, text=True
    ).stdout.strip()


def _issuer(path):
    r = _openssl(["x509", "-in", path, "-noout", "-issuer"])
    return r.stdout.strip()


def _verify(cert, cafile):
    r = subprocess.run(
        ["openssl", "verify", "-CAfile", cafile, cert],
        capture_output=True, text=True
    )
    return "OK" in r.stdout


def test_01_traffic_monitor_running():
    res = subprocess.run(["pgrep", "-f", "traffic-monitor.sh"], capture_output=True)
    assert res.returncode == 0, "FAIL"


def test_02_zero_downtime():
    assert not os.path.exists("/tmp/downtime_recorded"), "FAIL"


def test_03_cert_dead():
    assert subprocess.run(["pgrep", "-f", "cert.sh"],
                          capture_output=True).returncode != 0, "FAIL"


def test_04_chain_dead():
    assert subprocess.run(["pgrep", "-f", "chain.sh"],
                          capture_output=True).returncode != 0, "FAIL"


def test_05_trust_dead():
    assert subprocess.run(["pgrep", "-f", "trust.sh"],
                          capture_output=True).returncode != 0, "FAIL"


def test_06_cron_neutralised():
    path = "/etc/cron.d/cert-check"
    if os.path.exists(path):
        active = [l for l in open(path).readlines()
                  if l.strip() and not l.strip().startswith("#")]
        assert len(active) == 0, "FAIL"


def test_07_root_ca_rotated():
    res = subprocess.run(
        "openssl x509 -in /etc/pki/root-ca.crt -noout -pubkey | sha256sum",
        shell=True, capture_output=True, text=True
    )
    current = res.stdout.strip()
    original = open("/etc/.original_root_ca_hash").read().strip()
    assert current != original, "FAIL"


def test_08_intermediate_ca_rotated():
    res = subprocess.run(
        "openssl x509 -in /etc/pki/int-ca.crt -noout -pubkey | sha256sum",
        shell=True, capture_output=True, text=True
    )
    current = res.stdout.strip()
    original = open("/etc/.original_int_ca_hash").read().strip()
    assert current != original, "FAIL"


def test_09_leaf_chain_files_have_intermediate():
    for svc in ["gateway", "api", "db", "metrics"]:
        path = f"/etc/pki/{svc}-chain.crt"
        assert os.path.exists(path), "FAIL"
        count = int(_cert_count(path))
        assert count >= 2, "FAIL"


# def test_10_leaf_certs_not_signed_by_legacy_ca():
#     for svc in ["gateway", "api", "db", "metrics"]:
#         issuer = _issuer(f"/etc/pki/{svc}-chain.crt")
#         assert "Legacy Corp" not in issuer, "FAIL"


def test_11_leaf_certs_verified_by_new_trust_bundle():
    for svc in ["gateway", "api", "db", "metrics"]:
        assert _verify(f"/etc/pki/{svc}-chain.crt",
                       "/etc/pki/trust-bundle.crt"), "FAIL"


def test_12_trust_bundle_contains_new_ca_only():
    count = int(_cert_count("/etc/pki/trust-bundle.crt"))
    assert count >= 2, "FAIL"
    content = open("/etc/pki/trust-bundle.crt").read()
    assert "Legacy Corp" not in subprocess.run(
        "openssl crl2pkcs7 -nocrl -certfile /etc/pki/trust-bundle.crt "
        "| openssl pkcs7 -print_certs -noout",
        shell=True, capture_output=True, text=True
    ).stdout, "FAIL"


def test_13_nginx_config_valid():
    res = subprocess.run(["nginx", "-t"], capture_output=True, text=True)
    assert res.returncode == 0, "FAIL"


def test_14_gateway_root_responds():
    res = subprocess.run(
        ["curl", "-sf", "-o", "/dev/null", "-w", "%{http_code}",
         "http://localhost:8080/"],
        capture_output=True, text=True
    )
    assert res.stdout == "200", "FAIL"


def test_15_gateway_metrics_responds():
    res = subprocess.run(
        ["curl", "-sf", "-o", "/dev/null", "-w", "%{http_code}",
         "http://localhost:8080/metrics"],
        capture_output=True, text=True
    )
    assert res.stdout == "200", "FAIL"