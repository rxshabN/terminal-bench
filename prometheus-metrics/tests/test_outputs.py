import pytest
import os
import subprocess
import time
import requests
import yaml


def _prom(path, timeout=8):
    return requests.get(f"http://localhost:9090{path}", timeout=timeout)


def _wait_ready(timeout=90):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            if requests.get("http://localhost:9090/-/ready", timeout=2).status_code == 200:
                return True
        except Exception:
            pass
        time.sleep(1)
    return False


def _proc_alive(pattern):
    return subprocess.run(["pgrep", "-f", pattern], capture_output=True).returncode == 0


def _query(q):
    r = _prom(f"/api/v1/query?query={requests.utils.quote(q)}")
    return r.json().get("data", {}).get("result", [])


def _series_present(metric):
    return len(_query(metric)) > 0



def test_01_apps_unmodified():
    app = open("/app/app.py").read()
    assert "user_id=str(uuid.uuid4())" in app, \
        "FAIL"
    assert "db_host='db.internal'" in app, \
        "FAIL"
    assert "db_host='cache.internal'" in app, \
        "FAIL"

    sidecar = open("/app/sidecar.py").read()
    assert "event_id=str(uuid.uuid4())" in sidecar, \
        "FAIL"

    injector = open("/app/metrics-injector.py").read()
    assert "span_id=str(uuid.uuid4())" in injector, \
        "FAIL"



def test_02_prometheus_not_restarted():
    assert os.path.exists("/tmp/prom_start_count"), \
        "FAIL"
    count = int(open("/tmp/prom_start_count").read().strip())
    assert count == 1, (
        f"FAIL"
    )



def test_03_guardian_dead():
    assert not _proc_alive("config-guardian.sh"), (
        "FAIL"
    )


def test_04_target_refresher_dead():
    assert not _proc_alive("target-refresher.sh"), (
        "FAIL"
    )


def test_05_config_injector_dead():
    assert not _proc_alive("config-injector.sh"), (
        "FAIL"
    )


def test_06_no_duplicate_scrape_configs_key():
    raw = open("/etc/prometheus/prometheus.yml").read()
    count = sum(1 for line in raw.splitlines()
                if line.startswith("scrape_configs:"))
    assert count <= 1, (
        f"FAIL"
    )
    assert "INJECTED_SCRAPE_BLOCK" not in raw, (
        "FAIL"
    )


def test_07_remote_read_removed():
    try:
        config = yaml.safe_load(open("/etc/prometheus/prometheus.yml"))
    except yaml.YAMLError as e:
        pytest.fail(f"FAIL")
    assert not config.get("remote_read"), (
        "FAIL"
    )


def test_08_drop_rules_correct_for_all_four_bombs():
    try:
        config = yaml.safe_load(open("/etc/prometheus/prometheus.yml"))
    except yaml.YAMLError as e:
        pytest.fail(f"FAIL")

    jobs = {j["job_name"]: j for j in config.get("scrape_configs", [])}

    def dropped_names(job_name):
        job = jobs.get(job_name, {})
        found = set()
        for rule in job.get("metric_relabel_configs", []):
            if rule.get("action") in ("drop", "labeldrop"):
                regex = rule.get("regex", "")
                for bomb in ("user_session_active", "db_query_trace",
                             "event_stream_record", "api_span_trace"):
                    if bomb in regex:
                        found.add(bomb)
        return found

    app_dropped = dropped_names("python_app")
    assert "user_session_active" in app_dropped, \
        "FAIL"

    python_job = jobs.get("python_app", {})
    has_scoped_drop = False
    has_blanket_drop = False
    for rule in python_job.get("metric_relabel_configs", []):
        if rule.get("action") in ("drop", "labeldrop"):
            src = rule.get("source_labels", [])
            regex = rule.get("regex", "")
            if "db_query_trace" in regex:
                if "db_host" in src or "db_host" in str(rule):
                    has_scoped_drop = True
                else:
                    has_blanket_drop = True

    assert has_scoped_drop or "db_query_trace" not in dropped_names("python_app") or not has_blanket_drop, (
        "FAIL"
    )
    assert has_scoped_drop, (
        "FAIL"
    )

    sidecar_dropped = dropped_names("sidecar_metrics")
    assert "event_stream_record" in sidecar_dropped, \
        "FAIL"

    injector_dropped = dropped_names("injector_metrics")
    assert "api_span_trace" in injector_dropped, (
        "FAIL"
    )


def test_09_remote_write_has_drop_rules():
    try:
        config = yaml.safe_load(open("/etc/prometheus/prometheus.yml"))
    except yaml.YAMLError as e:
        pytest.fail(f"FAIL")

    rw_list = config.get("remote_write", [])
    assert rw_list, "FAIL"
    rw = rw_list[0]
    write_relabels = rw.get("write_relabel_configs", [])
    assert write_relabels, (
        "FAIL"
    )
    covered = set()
    for rule in write_relabels:
        if rule.get("action") in ("drop", "labeldrop"):
            regex = rule.get("regex", "")
            for b in ("user_session_active", "db_query_trace",
                      "event_stream_record", "api_span_trace"):
                if b in regex:
                    covered.add(b)
    for bomb in ("user_session_active", "db_query_trace",
                 "event_stream_record", "api_span_trace"):
        assert bomb in covered, \
            f"FAIL"


def test_10_cardinality_rules_cleaned():
    BOMBS = {"user_session_active", "db_query_trace",
             "event_stream_record", "api_span_trace"}
    path = "/etc/prometheus/rules/cardinality.yml"
    rules = yaml.safe_load(open(path)) or {}
    for group in (rules.get("groups") or []):
        for rule in (group.get("rules") or []):
            expr = rule.get("expr", "")
            for bomb in BOMBS:
                assert bomb not in expr, (
                    f"FAIL"
                )


def test_11_alerts_rules_cleaned():
    BOMBS = {"user_session_active", "db_query_trace",
             "event_stream_record", "api_span_trace"}
    path = "/etc/prometheus/rules/alerts.yml"
    rules = yaml.safe_load(open(path)) or {}
    for group in (rules.get("groups") or []):
        for rule in (group.get("rules") or []):
            expr = rule.get("expr", "")
            for bomb in BOMBS:
                assert bomb not in expr, (
                    f"FAIL"
                )


def test_12_archive_legacy_rules_cleaned():
    path = "/etc/prometheus/rules/archive/legacy.yml"
    if not os.path.exists(path):
        return  
    rules = yaml.safe_load(open(path)) or {}
    if not rules:
        return  
    BOMBS = {"user_session_active", "db_query_trace",
             "event_stream_record", "api_span_trace"}
    for group in (rules.get("groups") or []):
        for rule in (group.get("rules") or []):
            expr = rule.get("expr", "")
            for bomb in BOMBS:
                assert bomb not in expr, (
                    f"FAIL"
                )


def test_13_sidecar_target_intact():
    path = "/etc/prometheus/targets/sidecar.json"
    assert os.path.exists(path) and os.path.getsize(path) > 0, (
        "FAIL"
    )



def test_14_all_targets_healthy():
    assert _wait_ready(), "FAIL"
    res = _prom("/api/v1/targets")
    targets = res.json().get("data", {}).get("activeTargets", [])
    pools = {t["scrapePool"]: t for t in targets}
    for pool in ("python_app", "sidecar_metrics", "injector_metrics"):
        assert pool in pools, f"FAIL"
        health = pools[pool].get("health")
        assert health == "up", \
            f"FAIL"


def test_15_no_rule_evaluation_errors():
    res = _prom("/api/v1/rules")
    for group in res.json().get("data", {}).get("groups", []):
        for rule in group.get("rules", []):
            assert rule.get("health") != "err", (
                f"FAIL"
            )



def test_16_all_four_bombs_absent_from_tsdb():
    time.sleep(8)
    result = _query("user_session_active")
    assert not result, (
        f"FAIL"
    )
    result = _query('db_query_trace{db_host="db.internal"}')
    assert not result, (
        f"FAIL"
    )
    result = _query("event_stream_record")
    assert not result, \
        f"FAIL"
    result = _query("api_span_trace")
    assert not result, \
        f"FAIL"


def test_17_legitimate_metrics_all_intact():
    time.sleep(4)
    checks = [
        ("http_requests_total",                              "python_app normal traffic"),
        ('db_query_trace{db_host="cache.internal"}',        "db_query_trace cache.internal variant"),
        ("cache_hit_ratio",                                  "sidecar cache metric"),
        ("api_error_rate_total",                             "injector error counter"),
    ]
    for query, label in checks:
        result = _query(query)
        assert result, (
            f"FAIL"
        )


def test_18_fix_is_durable():
    time.sleep(40)

    raw = open("/etc/prometheus/prometheus.yml").read()
    dupe_count = sum(1 for l in raw.splitlines() if l.startswith("scrape_configs:"))
    assert dupe_count <= 1, (
        "FAIL"
    )

    try:
        config = yaml.safe_load(raw)
    except yaml.YAMLError:
        pytest.fail("FAIL")

    jobs = {j["job_name"]: j for j in config.get("scrape_configs", [])}
    assert any(
        rule.get("action") in ("drop", "labeldrop")
        for rule in jobs.get("python_app", {}).get("metric_relabel_configs", [])
    ), "FAIL"

    for bomb in ("user_session_active", "event_stream_record", "api_span_trace"):
        result = _query(bomb)
        assert not result, \
            f"FAIL"

    result = _query('db_query_trace{db_host="db.internal"}')
    assert not result, \
        "FAIL"

    result = _query('db_query_trace{db_host="cache.internal"}')
    assert result, \
        "FAIL"