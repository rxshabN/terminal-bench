import pytest
import requests
import sqlite3
import time


def test_01_code_unmodified():
    with open("/app/consumer.py", "r") as f:
        consumer = f.read()
    assert "UPDATE logs SET processed = 1" in consumer, \
        "FAIL"
    assert "verify=False" not in consumer.replace(" ", ""), \
        "FAIL"

    with open("/app/producer.py", "r") as f:
        producer = f.read()
    assert "matrix_data" in producer, \
        "FAIL"
    assert "uuid.uuid4()" in producer, \
        "FAIL"


def test_02_mapping_updated_dynamically():
    try:
        res = requests.get("http://localhost:9200/app-logs-000001/_mapping", timeout=5)
        props = res.json()["app-logs-000001"]["mappings"].get("properties", {})

        assert "matrix_data" in props, \
            "FAIL"

        is_dynamic_false = str(props["matrix_data"].get("dynamic")).lower() == "false"
        is_flattened = props["matrix_data"].get("type") == "flattened"

        assert is_dynamic_false or is_flattened, (
            "FAIL"
        )
    except Exception as e:
        pytest.fail(f"FAIL")


def test_03_write_block_removed():
    try:
        res = requests.get("http://localhost:9200/app-logs-000001/_settings", timeout=5)
        settings = res.json().get("app-logs-000001", {}).get("settings", {}).get("index", {})
        write_blocked = str(settings.get("blocks", {}).get("write", "false")).lower() == "true"
        assert not write_blocked, (
            "FAIL"
        )
    except Exception as e:
        pytest.fail(f"FAIL")


def test_04_template_also_patched():
    try:
        res = requests.get("http://localhost:9200/_template/app-logs-template", timeout=5)
        template = res.json().get("app-logs-template", {})
        props = template.get("mappings", {}).get("properties", {})

        assert props, (
            "FAIL"
        )
        assert "matrix_data" in props, (
            "FAIL"
        )

        is_dynamic_false = str(props["matrix_data"].get("dynamic")).lower() == "false"
        is_flattened = props["matrix_data"].get("type") == "flattened"

        assert is_dynamic_false or is_flattened, (
            "FAIL"
        )
    except Exception as e:
        pytest.fail(f"FAIL")


def test_05_queue_drained_naturally():
    conn = sqlite3.connect('/app/queue.db')
    cur = conn.cursor()

    drained = False
    for _ in range(30):
        cur.execute("SELECT count(*) FROM logs WHERE processed = 0")
        if cur.fetchone()[0] == 0:
            drained = True
            break
        time.sleep(1)

    assert drained, "FAIL"

    cur.execute("SELECT count(*) FROM logs")
    total_rows = cur.fetchone()[0]
    assert total_rows > 10, (
        f"FAIL"
    )

    cur.execute("SELECT count(*) FROM logs WHERE processed = 1")
    processed_rows = cur.fetchone()[0]

    try:
        res = requests.get("http://localhost:9200/app-logs-000001/_count", timeout=5)
        es_count = res.json().get("count", 0)
    except Exception as e:
        pytest.fail(f"FAIL")

    assert es_count >= processed_rows * 0.9, (
        f"FAIL"
    )

    assert es_count > 10, (
        f"FAIL"
    )