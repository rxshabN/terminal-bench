import pytest
from pymongo import MongoClient
from datetime import datetime

@pytest.fixture(scope="module")
def db():
    client = MongoClient("mongodb://localhost:27017/")
    if "trading_analytics" not in client.list_database_names():
        pytest.fail("CRITICAL: Database 'trading_analytics' does not exist.")
    return client.trading_analytics.executed_orders

def test_scope_01_exact_count(db):
    count = db.count_documents({})
    assert count == 20, f"FAIL: Migration count mismatch."

def test_scope_02_exclusions(db):
    legacy = db.find_one({"order_id": 10010})
    assert legacy is None, "FAIL: Migrated a record marked '_legacy_migrated=true'."
    rejected = db.find_one({"order_id": 10014})
    assert rejected is None, "FAIL: Migrated a 'rejected' compliance order."
    cancelled_empty = db.find_one({"order_id": 10012})
    assert cancelled_empty is None, "FAIL: Migrated a cancelled order with zero fills."

def test_finance_01_global_checksum_usd(db):
    pipeline = [
        {"$group": {"_id": None, "total": {"$sum": "$financials.net_value_usd"}}}
    ]
    res = list(db.aggregate(pipeline))

    if not res:
        pytest.fail("FAIL: Could not aggregate 'financials.net_value_usd'. Field missing or empty.")

    total = res[0]['total']
    print(f"\n[FINANCE] Total Net Value USD Calculated: ${total:,.2f}")
    assert 34000000.0 < total < 35000000.0, \
        f"FAIL: Financial Checksum mismatch. Calculated: ${total:,.2f}."
def test_finance_02_precision_types(db):
    doc = db.find_one({"order_id": 10001})
    gross = doc.get('financials', {}).get('gross_value')
    assert isinstance(gross, float), f"FAIL: Financials are stored as {type(gross)}, expected Float."

def test_schema_01_structure(db):
    doc = db.find_one({"order_id": 10001})
    assert doc, "Order 10001 missing."
    required_root = ["_id", "order_id", "client", "account", "instrument", "financials", "execution_summary", "compliance", "timestamps", "routing", "order_details"]
    for key in required_root:
        assert key in doc, f"FAIL: Schema violation. Missing root key: '{key}'"
    assert "tier" in doc["client"], "FAIL: Schema violation. 'client.tier' object missing."
    assert "commission_rate" in doc["client"]["tier"], "FAIL: Schema violation. 'client.tier.commission_rate' missing."

    assert "asset_class" in doc["instrument"], "FAIL: Schema violation. 'instrument.asset_class' object missing."
    assert "risk_weight" in doc["instrument"]["asset_class"], "FAIL: Schema violation. 'instrument.asset_class.risk_weight' missing."
    assert doc["_id"] == "ORD-2024-1115-00001", "FAIL: MongoDB _id must be the Order Reference string."

def test_schema_02_denormalization_accuracy(db):
    doc = db.find_one({"order_id": 10001})

    assert doc["client"]["legal_name"] == "Blackrock Capital Partners LP", "FAIL: Client Join incorrect."
    assert doc["instrument"]["symbol"] == "AAPL", "FAIL: Instrument Join incorrect."
    assert doc["account"]["number"] == "BRC-MAIN-001", "FAIL: Account Join incorrect."

def test_edge_01_partial_cancel_inclusion(db):
    doc = db.find_one({"order_id": 10013})
    assert doc, "FAIL"
    assert doc['order_details']['quantity']['filled'] > 0, "FAIL"
def test_edge_02_parent_hierarchy(db):
    child = db.find_one({"order_id": 10017})
    assert child, "Order 10017 missing."

    expected_parent = "ORD-2024-1115-00006"
    actual_parent = child.get("parent_order_reference")

    assert actual_parent == expected_parent, \
        f"FAIL: Hierarchy resolution failed. Expected '{expected_parent}', got '{actual_parent}'."
def test_edge_03_execution_aggregation(db):
    doc = db.find_one({"order_id": 10006})
    summary = doc.get("execution_summary", {})
    count = summary.get("count")
    assert count == 5, f"FAIL"

def test_scope_03_no_duplicates(db):
    total = db.count_documents({})
    distinct = len(db.distinct("_id"))
    assert total == distinct, "FAIL"

def test_schema_03_denorm_breadth(db):
    doc = db.find_one({"order_id": 10007})
    assert doc["client"]["tier"]["code"] == "RETAIL", "FAIL"
    
    doc = db.find_one({"order_id": 10018})
    assert doc["client"]["tier"]["commission_rate"] < 0.001, "FAIL"