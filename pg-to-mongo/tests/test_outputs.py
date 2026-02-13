import pytest
from pymongo import MongoClient
from datetime import datetime

@pytest.fixture(scope="module")
def db():
    client = MongoClient("mongodb://localhost:27017/")
    if "trading_analytics" not in client.list_database_names():
        pytest.fail("CRITICAL: Database 'trading_analytics' does not exist.")
    return client.trading_analytics.executed_orders

# pillar 1 - migration scope

def test_scope_01_exact_count(db):
    count = db.count_documents({})
    assert count == 20, f"FAIL: Migration count mismatch. Expected 20, found {count}."

def test_scope_02_exclusions(db):
    assert db.find_one({"order_id": 10010}) is None, "FAIL: Included legacy migrated order."
    assert db.find_one({"order_id": 10014}) is None, "FAIL: Included rejected compliance order."
    assert db.find_one({"order_id": 10012}) is None, "FAIL: Included cancelled order with 0 fills."

def test_scope_03_closed_account_excluded(db):
    doc = db.find_one({"client.client_id": 1005})
    assert doc is None, "FAIL: Migrated an order belonging to a closed client account."

def test_scope_04_no_duplicates(db):
    total = db.count_documents({})
    distinct = len(db.distinct("_id"))
    assert total == distinct, "FAIL: Duplicate documents detected."

# pillar 2 - financial integrity

def test_finance_01_global_checksum_usd(db):
    pipeline = [{"$group": {"_id": None, "total": {"$sum": "$financials.net_value_usd"}}}]
    res = list(db.aggregate(pipeline))
    if not res:
        pytest.fail("FAIL: Could not aggregate 'financials.net_value_usd'.")
    total = res[0]['total']
    print(f"\n[FINANCE] Total Net Value USD Calculated: ${total:,.2f}")
    assert 153_000_000.0 < total < 154_000_000.0, \
        f"FAIL: Financial Checksum mismatch."

def test_finance_02_precision_types(db):
    doc = db.find_one({"order_id": 10001})
    fin = doc["financials"]
    for field in ["gross_value", "net_value", "net_value_usd", "exchange_rate"]:
        val = fin[field]
        assert isinstance(val, (int, float)), \
            f"FAIL: financials.{field} is {type(val).__name__}, expected float."

def test_finance_03_futures_multiplier(db):
    doc = db.find_one({"order_id": 10019})
    assert doc, "FAIL: Futures order 10019 missing."
    gross = doc["financials"]["gross_value"]
    assert abs(gross - 15_112_500.0) < 100.0, \
        f"FAIL"

def test_finance_04_buy_sell_direction(db):
    buy = db.find_one({"order_id": 10001})
    assert buy["financials"]["net_value"] >= buy["financials"]["gross_value"], \
        "FAIL: Buy order net_value should be >= gross_value (costs are added)."
    sell = db.find_one({"order_id": 10008})
    assert sell, "FAIL: Order 10008 missing."
    assert sell["financials"]["net_value"] <= sell["financials"]["gross_value"], \
        "FAIL: Sell order net_value should be <= gross_value (costs are subtracted)."

# pillar 3 - schema accuracy

def test_schema_01_structure(db):
    doc = db.find_one({"order_id": 10001})
    assert doc, "Order 10001 missing."
    required = ["client", "account", "instrument", "financials",
                "execution_summary", "compliance", "timestamps",
                "routing", "order_details"]
    for key in required:
        assert key in doc, f"FAIL: Missing root key '{key}'."
    assert "commission_rate" in doc["client"]["tier"], \
        "FAIL: 'client.tier.commission_rate' missing."
    assert "risk_weight" in doc["instrument"]["asset_class"], \
        "FAIL: 'instrument.asset_class.risk_weight' missing."
    assert doc["_id"] == "ORD-2024-1115-00001", \
        "FAIL: _id must be the order_reference string."

def test_schema_02_denormalization(db):
    doc = db.find_one({"order_id": 10001})
    assert doc["client"]["legal_name"] == "Blackrock Capital Partners LP", \
        "FAIL: Client join incorrect."
    assert doc["instrument"]["symbol"] == "AAPL", \
        "FAIL: Instrument join incorrect."
    assert doc["account"]["number"] == "BRC-MAIN-001", \
        "FAIL: Account join incorrect."

def test_schema_03_denorm_breadth(db):
    doc = db.find_one({"order_id": 10007})
    assert doc["client"]["tier"]["code"] == "RETAIL", \
        "FAIL: Retail tier not denormalized correctly."
    doc = db.find_one({"order_id": 10018})
    assert doc["client"]["tier"]["commission_rate"] < 0.001, \
        "FAIL: Market maker commission rate incorrect."

def test_schema_04_fill_rate(db):
    doc = db.find_one({"order_id": 10013})
    assert doc, "FAIL: Order 10013 missing."
    qty = doc["order_details"]["quantity"]
    expected = round(qty["filled"] / qty["ordered"], 4)
    assert abs(qty["fill_rate"] - expected) < 0.001, \
        f"FAIL: fill_rate incorrect. Got {qty['fill_rate']}, expected {expected}."

def test_schema_05_remaining_quantity(db):
    doc = db.find_one({"order_id": 10011})
    assert doc, "FAIL: Order 10011 missing."
    qty = doc["order_details"]["quantity"]
    assert abs(qty["remaining"] - 2500.0) < 0.01, \
        f"FAIL: remaining incorrect. Got {qty['remaining']}, expected 2500."

def test_schema_06_routing(db) -> None:
    doc = db.find_one({"order_id": 10001})
    r = doc.get("routing", {})
    assert r.get("source") == "fix", \
        f"FAIL: routing.source incorrect. Got '{r.get('source')}'."
    assert r.get("routed_to") == "NASDAQ", \
        f"FAIL: routing.routed_to incorrect. Got '{r.get('routed_to')}'."
    assert r.get("trader_id") == "jwong", \
        f"FAIL: routing.trader_id incorrect. Got '{r.get('trader_id')}'."

def test_schema_07_timestamp_format(db):
    doc = db.find_one({"order_id": 10001})
    ts = doc["timestamps"]
    placed = ts["placed_at"]
    assert isinstance(placed, (datetime, str)), \
        f"FAIL: placed_at is {type(placed).__name__}, expected datetime or ISO string."
    if isinstance(placed, str):
        assert "T" in placed, "FAIL: placed_at not in ISO 8601 format."
    sd = ts["settlement_date"]
    assert isinstance(sd, str), \
        f"FAIL: settlement_date is {type(sd).__name__}, expected string."
    assert "T" not in sd, \
        "FAIL: settlement_date should be YYYY-MM-DD, not an ISODate timestamp."

# pillar 4 - edge cases

def test_edge_01_partial_cancel_inclusion(db):
    doc = db.find_one({"order_id": 10013})
    assert doc, "FAIL: Filtered out Order 10013 (cancelled with partial fills)."
    assert doc["order_details"]["quantity"]["filled"] > 0, \
        "FAIL: Cancelled order 10013 should have filled > 0."

def test_edge_02_parent_hierarchy(db):
    child = db.find_one({"order_id": 10017})
    assert child, "FAIL: Order 10017 missing."
    assert child.get("parent_order_reference") == "ORD-2024-1115-00006", \
        f"FAIL: Parent reference not resolved. Got '{child.get('parent_order_reference')}'."

def test_edge_03_execution_aggregation(db):
    doc = db.find_one({"order_id": 10006})
    count = doc.get("execution_summary", {}).get("count")
    assert count == 5, \
        f"FAIL: Execution aggregation error. Found {count}, expected 5."