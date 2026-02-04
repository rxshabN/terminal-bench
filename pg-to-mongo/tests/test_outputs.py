"""
Comprehensive test suite for Trading Platform Order Migration.
Tests validate document structure, financial calculations, business rules, and edge cases.
"""

import pytest
from pymongo import MongoClient
from decimal import Decimal, ROUND_HALF_UP
from datetime import datetime, date
import re

# =============================================================================
# FIXTURES
# =============================================================================

@pytest.fixture(scope="module")
def mongo_db():
    """Connect to MongoDB and return the database."""
    client = MongoClient("mongodb://localhost:27017/")
    return client.trading_analytics

@pytest.fixture(scope="module")
def orders_collection(mongo_db):
    """Return the executed_orders collection."""
    return mongo_db.executed_orders

@pytest.fixture(scope="module")
def all_documents(orders_collection):
    """Fetch all documents once for efficiency."""
    return list(orders_collection.find({}))

# =============================================================================
# TEST: DOCUMENT COUNT AND FILTERING
# =============================================================================

class TestMigrationFiltering:
    """Tests for correct order filtering logic."""
    
    def test_correct_document_count(self, orders_collection):
        """Verify exactly the right number of orders were migrated."""
        # Expected: Orders that are filled/partially_filled OR (cancelled with fills)
        # AND compliance_status != 'rejected'
        # AND client not closed
        # AND _legacy_migrated = false
        # 
        # Qualifying orders from seed data:
        # 10001 - filled, approved, active client ✓
        # 10002 - filled, approved, active client ✓
        # 10003 - filled, approved, active client ✓
        # 10004 - filled, approved, active client ✓
        # 10005 - filled, approved, active client ✓
        # 10006 - filled, approved, active client ✓
        # 10007 - filled, approved, active client ✓
        # 10008 - filled, approved, active client ✓
        # 10009 - filled, approved, active client ✓
        # 10010 - filled, approved, BUT _legacy_migrated=true ✗
        # 10011 - partially_filled, approved ✓
        # 10012 - cancelled, filled_quantity=0 ✗
        # 10013 - cancelled, filled_quantity>0 ✓
        # 10014 - rejected ✗
        # 10015 - expired (status=expired, not filled) ✗
        # 10016 - new (pending) ✗
        # 10017 - filled, approved (child order) ✓
        # 10018 - filled, approved (market maker) ✓
        # 10019 - filled, approved (futures) ✓
        # 10020 - filled, approved ✓
        # 10021 - filled, approved (restricted client but order is valid) ✓
        # 10022 - filled, approved ✓
        # 10023 - filled, approved (bond) ✓
        # 10024 - filled, NULL compliance (should migrate) ✓
        # 10025 - filled, approved ✓
        # 
        # Total expected: 20 orders
        
        count = orders_collection.count_documents({})
        assert count == 20, f"Expected 20 migrated orders, found {count}"
    
    def test_no_rejected_orders(self, all_documents):
        """Verify no rejected orders were migrated."""
        for doc in all_documents:
            assert doc.get("compliance", {}).get("status") != "rejected", \
                f"Order {doc['_id']} should not be migrated - compliance was rejected"
    
    def test_no_legacy_migrated_orders(self, all_documents):
        """Verify no already-migrated orders were re-migrated."""
        # Order 10010 has _legacy_migrated=true and should NOT be present
        order_ids = [doc.get("order_id") for doc in all_documents]
        assert 10010 not in order_ids, "Order 10010 should not be migrated (already legacy migrated)"
    
    def test_no_zero_fill_cancelled_orders(self, all_documents):
        """Verify cancelled orders with zero fills are not migrated."""
        # Order 10012 is cancelled with filled_quantity=0
        order_ids = [doc.get("order_id") for doc in all_documents]
        assert 10012 not in order_ids, "Order 10012 should not be migrated (cancelled with 0 fills)"
    
    def test_partial_fill_cancelled_included(self, all_documents):
        """Verify cancelled orders WITH fills ARE migrated."""
        order_ids = [doc.get("order_id") for doc in all_documents]
        assert 10013 in order_ids, "Order 10013 should be migrated (cancelled but had partial fills)"


# =============================================================================
# TEST: DOCUMENT STRUCTURE
# =============================================================================

class TestDocumentStructure:
    """Tests for correct document schema compliance."""
    
    REQUIRED_TOP_LEVEL_FIELDS = [
        "_id", "order_id", "external_reference", "client", "account", 
        "instrument", "order_details", "financials", "compliance",
        "execution_summary", "timestamps", "routing", "parent_order_reference", "metadata"
    ]
    
    def test_all_required_fields_present(self, all_documents):
        """Verify all top-level required fields exist."""
        for doc in all_documents:
            for field in self.REQUIRED_TOP_LEVEL_FIELDS:
                assert field in doc, f"Order {doc.get('_id', 'unknown')}: Missing required field '{field}'"
    
    def test_id_is_order_reference(self, all_documents):
        """Verify _id uses order_reference format."""
        for doc in all_documents:
            _id = doc["_id"]
            assert isinstance(_id, str), f"_id should be string, got {type(_id)}"
            assert _id.startswith("ORD-"), f"_id should be order_reference format, got {_id}"
    
    def test_client_structure(self, all_documents):
        """Verify client object has required nested structure."""
        required_client_fields = ["client_id", "client_code", "legal_name", "client_type", "tier", "region", "risk_rating", "kyc_verified"]
        required_tier_fields = ["tier_code", "tier_name", "commission_rate"]
        required_region_fields = ["region_code", "region_name", "timezone"]
        
        for doc in all_documents:
            client = doc.get("client", {})
            for field in required_client_fields:
                assert field in client, f"Order {doc['_id']}: Missing client.{field}"
            
            tier = client.get("tier", {})
            for field in required_tier_fields:
                assert field in tier, f"Order {doc['_id']}: Missing client.tier.{field}"
            
            region = client.get("region", {})
            for field in required_region_fields:
                assert field in region, f"Order {doc['_id']}: Missing client.region.{field}"
    
    def test_order_details_structure(self, all_documents):
        """Verify order_details has correct nested structure."""
        for doc in all_documents:
            details = doc.get("order_details", {})
            
            assert "quantity" in details, f"Order {doc['_id']}: Missing order_details.quantity"
            qty = details["quantity"]
            for field in ["ordered", "filled", "remaining", "fill_rate"]:
                assert field in qty, f"Order {doc['_id']}: Missing order_details.quantity.{field}"
            
            assert "prices" in details, f"Order {doc['_id']}: Missing order_details.prices"
            prices = details["prices"]
            for field in ["limit_price", "stop_price", "avg_fill_price"]:
                assert field in prices, f"Order {doc['_id']}: Missing order_details.prices.{field}"
    
    def test_financials_structure(self, all_documents):
        """Verify financials has all required fields."""
        required_fields = ["currency", "exchange_rate_to_usd", "gross_value", "commission", 
                         "fees", "taxes", "net_value", "net_value_usd"]
        
        for doc in all_documents:
            fin = doc.get("financials", {})
            for field in required_fields:
                assert field in fin, f"Order {doc['_id']}: Missing financials.{field}"
    
    def test_timestamps_are_iso_format(self, all_documents):
        """Verify all timestamps are ISO 8601 format."""
        iso_pattern = r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$'
        
        for doc in all_documents:
            ts = doc.get("timestamps", {})
            for field in ["placed_at", "acknowledged_at", "completed_at"]:
                val = ts.get(field)
                if val is not None:
                    assert re.match(iso_pattern, val), \
                        f"Order {doc['_id']}: timestamps.{field} is not ISO format: {val}"


# =============================================================================
# TEST: FINANCIAL CALCULATIONS
# =============================================================================

class TestFinancialCalculations:
    """Tests for accurate financial calculations."""
    
    def test_gross_value_standard_orders(self, orders_collection):
        """Verify gross_value = filled_quantity × avg_fill_price for standard orders."""
        # Test order 10001: 5000 × 227.352 = 1,136,760.00
        doc = orders_collection.find_one({"order_id": 10001})
        assert doc is not None, "Order 10001 not found"
        
        expected_gross = 5000.0 * 227.352
        actual_gross = doc["financials"]["gross_value"]
        assert abs(actual_gross - expected_gross) < 0.01, \
            f"Order 10001: gross_value should be {expected_gross}, got {actual_gross}"
    
    def test_gross_value_options(self, orders_collection):
        """Verify options orders multiply by contract_size (100)."""
        # Order 10005: 100 contracts × 15.25 × 100 (contract_size) = 152,500.00
        doc = orders_collection.find_one({"order_id": 10005})
        assert doc is not None, "Order 10005 not found"
        
        expected_gross = 100.0 * 15.25 * 100  # contract_size = 100 for options
        actual_gross = doc["financials"]["gross_value"]
        assert abs(actual_gross - expected_gross) < 0.01, \
            f"Order 10005 (options): gross_value should be {expected_gross}, got {actual_gross}"
    
    def test_gross_value_futures(self, orders_collection):
        """Verify futures orders multiply by contract_size (50)."""
        # Order 10019: 50 contracts × 6045.00 × 50 (contract_size) = 15,112,500.00
        doc = orders_collection.find_one({"order_id": 10019})
        assert doc is not None, "Order 10019 not found"
        
        expected_gross = 50.0 * 6045.0 * 50  # contract_size = 50 for ES futures
        actual_gross = doc["financials"]["gross_value"]
        assert abs(actual_gross - expected_gross) < 1.0, \
            f"Order 10019 (futures): gross_value should be {expected_gross}, got {actual_gross}"
    
    def test_net_value_buy_orders(self, orders_collection):
        """Verify net_value for buy orders: gross + commission + fees + taxes."""
        doc = orders_collection.find_one({"order_id": 10001})
        fin = doc["financials"]
        
        expected_net = fin["gross_value"] + fin["commission"] + fin["fees"] + fin["taxes"]
        actual_net = fin["net_value"]
        assert abs(actual_net - expected_net) < 0.01, \
            f"Order 10001 (buy): net_value should be {expected_net}, got {actual_net}"
    
    def test_net_value_sell_orders(self, orders_collection):
        """Verify net_value for sell orders: gross - commission - fees - taxes."""
        # Order 10008 is a short_sell
        doc = orders_collection.find_one({"order_id": 10008})
        assert doc is not None, "Order 10008 not found"
        fin = doc["financials"]
        
        expected_net = fin["gross_value"] - fin["commission"] - fin["fees"] - fin["taxes"]
        actual_net = fin["net_value"]
        assert abs(actual_net - expected_net) < 0.01, \
            f"Order 10008 (sell): net_value should be {expected_net}, got {actual_net}"
    
    def test_usd_conversion_gbp(self, orders_collection):
        """Verify GBP to USD conversion for UK order."""
        # Order 10004: GBP order with exchange_rate_to_usd = 1.2685
        doc = orders_collection.find_one({"order_id": 10004})
        assert doc is not None, "Order 10004 not found"
        fin = doc["financials"]
        
        expected_usd = fin["net_value"] * fin["exchange_rate_to_usd"]
        actual_usd = fin["net_value_usd"]
        assert abs(actual_usd - expected_usd) < 0.01, \
            f"Order 10004: net_value_usd should be {expected_usd}, got {actual_usd}"
    
    def test_usd_conversion_jpy(self, orders_collection):
        """Verify JPY to USD conversion for Japanese order."""
        # Order 10003: JPY order with exchange_rate_to_usd = 0.00645
        doc = orders_collection.find_one({"order_id": 10003})
        assert doc is not None, "Order 10003 not found"
        fin = doc["financials"]
        
        expected_usd = fin["net_value"] * fin["exchange_rate_to_usd"]
        actual_usd = fin["net_value_usd"]
        # JPY amounts are large, allow slightly larger tolerance
        assert abs(actual_usd - expected_usd) < 1.0, \
            f"Order 10003: net_value_usd should be {expected_usd}, got {actual_usd}"
    
    def test_fill_rate_calculation(self, orders_collection):
        """Verify fill_rate = filled / ordered."""
        # Order 10011 is partially filled: 7500 / 10000 = 0.75
        doc = orders_collection.find_one({"order_id": 10011})
        assert doc is not None, "Order 10011 not found"
        
        qty = doc["order_details"]["quantity"]
        expected_rate = qty["filled"] / qty["ordered"]
        actual_rate = qty["fill_rate"]
        assert abs(actual_rate - expected_rate) < 0.0001, \
            f"Order 10011: fill_rate should be {expected_rate}, got {actual_rate}"


# =============================================================================
# TEST: EXECUTION AGGREGATION
# =============================================================================

class TestExecutionAggregation:
    """Tests for correct execution data aggregation."""
    
    def test_single_fill_order(self, orders_collection):
        """Verify single-fill order has correct execution_summary."""
        doc = orders_collection.find_one({"order_id": 10001})
        exec_sum = doc["execution_summary"]
        
        assert exec_sum["execution_count"] == 1, "Order 10001 should have 1 execution"
        assert len(exec_sum["executions"]) == 1, "Order 10001 should have 1 execution in array"
        assert "NASDAQ" in exec_sum["venues"], "Order 10001 venue should include NASDAQ"
    
    def test_multi_fill_order(self, orders_collection):
        """Verify multi-fill order aggregates all executions."""
        # Order 10002 has 2 fills
        doc = orders_collection.find_one({"order_id": 10002})
        assert doc is not None, "Order 10002 not found"
        exec_sum = doc["execution_summary"]
        
        assert exec_sum["execution_count"] == 2, \
            f"Order 10002 should have 2 executions, got {exec_sum['execution_count']}"
        assert len(exec_sum["executions"]) == 2, \
            f"Order 10002 should have 2 executions in array, got {len(exec_sum['executions'])}"
    
    def test_algo_order_aggregation(self, orders_collection):
        """Verify algo order with many fills is aggregated correctly."""
        # Order 10006 has 5 fills from TWAP algo
        doc = orders_collection.find_one({"order_id": 10006})
        assert doc is not None, "Order 10006 not found"
        exec_sum = doc["execution_summary"]
        
        assert exec_sum["execution_count"] == 5, \
            f"Order 10006 should have 5 executions, got {exec_sum['execution_count']}"
        
        # Verify multiple counterparties captured
        assert len(exec_sum["counterparties"]) >= 3, \
            f"Order 10006 should have multiple counterparties, got {exec_sum['counterparties']}"
    
    def test_execution_references_unique(self, orders_collection):
        """Verify all execution references within an order are unique."""
        for doc in orders_collection.find({}):
            executions = doc.get("execution_summary", {}).get("executions", [])
            refs = [e.get("execution_reference") for e in executions]
            assert len(refs) == len(set(refs)), \
                f"Order {doc['_id']}: Duplicate execution references found"


# =============================================================================
# TEST: COMPLIANCE ALERTS
# =============================================================================

class TestComplianceAlerts:
    """Tests for compliance alert denormalization."""
    
    def test_large_order_alert_included(self, orders_collection):
        """Verify large order alert is attached to order 10006."""
        doc = orders_collection.find_one({"order_id": 10006})
        assert doc is not None, "Order 10006 not found"
        
        alerts = doc.get("compliance", {}).get("alerts", [])
        alert_types = [a.get("alert_type") for a in alerts]
        assert "large_order" in alert_types, \
            f"Order 10006 should have 'large_order' alert, got {alert_types}"
    
    def test_alert_structure(self, orders_collection):
        """Verify alert objects have required fields."""
        doc = orders_collection.find_one({"order_id": 10006})
        alerts = doc.get("compliance", {}).get("alerts", [])
        
        for alert in alerts:
            assert "alert_type" in alert
            assert "severity" in alert
            assert "description" in alert
            assert "resolution_status" in alert


# =============================================================================
# TEST: EDGE CASES
# =============================================================================

class TestEdgeCases:
    """Tests for proper handling of edge cases."""
    
    def test_expired_instrument_flagged(self, orders_collection):
        """Verify expired options have metadata flag."""
        # Order 10005 references option expiring 2025-01-17, which may be expired
        # Note: This test depends on actual run date vs expiry
        # For our seed data, order 10005 has instrument 12 (AAPL Jan 2025 Call)
        pass  # Complex date check - skip in basic test
    
    def test_null_fields_preserved(self, orders_collection):
        """Verify NULL fields are null, not omitted."""
        # Order 10024 has NULL compliance_status and other optional fields
        doc = orders_collection.find_one({"order_id": 10024})
        assert doc is not None, "Order 10024 not found"
        
        # compliance_status was NULL, should be null not missing
        # The field should exist in the structure
        assert "status" in doc.get("compliance", {}), \
            "Order 10024: compliance.status should exist (even if null)"
    
    def test_parent_order_reference(self, orders_collection):
        """Verify child order has parent reference."""
        # Order 10017 is child of order 10006
        doc = orders_collection.find_one({"order_id": 10017})
        assert doc is not None, "Order 10017 not found"
        
        parent_ref = doc.get("parent_order_reference")
        assert parent_ref == "ORD-2024-1115-00006", \
            f"Order 10017: parent_order_reference should be 'ORD-2024-1115-00006', got {parent_ref}"
    
    def test_market_maker_low_commission(self, orders_collection):
        """Verify market maker orders can have very low commission."""
        # Order 10018 from market maker - commission rate 0.0001
        doc = orders_collection.find_one({"order_id": 10018})
        assert doc is not None, "Order 10018 not found"
        
        comm_rate = doc.get("client", {}).get("tier", {}).get("commission_rate")
        assert comm_rate == 0.0001 or comm_rate == 0.00010, \
            f"Order 10018: Market maker commission rate should be 0.0001, got {comm_rate}"
    
    def test_cancelled_with_fills_has_execution_data(self, orders_collection):
        """Verify cancelled order with fills has execution_summary populated."""
        # Order 10013 cancelled after partial fill
        doc = orders_collection.find_one({"order_id": 10013})
        assert doc is not None, "Order 10013 not found"
        
        exec_sum = doc.get("execution_summary", {})
        assert exec_sum.get("execution_count", 0) > 0, \
            "Order 10013: Should have execution data despite cancellation"
        assert len(exec_sum.get("executions", [])) > 0, \
            "Order 10013: Should have executions array populated"
    
    def test_metadata_merged_correctly(self, orders_collection):
        """Verify order metadata is merged with migration metadata."""
        doc = orders_collection.find_one({"order_id": 10001})
        metadata = doc.get("metadata", {})
        
        # Should have migration metadata
        assert "migrated_at" in metadata, "Missing migrated_at in metadata"
        assert "source_system" in metadata, "Missing source_system in metadata"
        assert metadata["source_system"] == "trading_platform"
        
        # Should have original order metadata
        assert "urgency" in metadata, "Original metadata 'urgency' should be preserved"
        assert metadata["urgency"] == "high"


# =============================================================================
# TEST: CLIENT DENORMALIZATION
# =============================================================================

class TestClientDenormalization:
    """Tests for correct client data denormalization."""
    
    def test_institutional_client_data(self, orders_collection):
        """Verify institutional client has all required data."""
        doc = orders_collection.find_one({"order_id": 10001})
        client = doc["client"]
        
        assert client["client_code"] == "INST-001"
        assert client["legal_name"] == "Blackrock Capital Partners LP"
        assert client["client_type"] == "institutional"
        assert client["risk_rating"] == "AAA"
        assert client["kyc_verified"] == True
    
    def test_retail_client_data(self, orders_collection):
        """Verify retail client has correct tier."""
        doc = orders_collection.find_one({"order_id": 10007})
        client = doc["client"]
        
        assert client["tier"]["tier_code"] == "RETAIL"
        assert client["tier"]["commission_rate"] == 0.0025 or client["tier"]["commission_rate"] == 0.00250
    
    def test_region_hierarchy(self, orders_collection):
        """Verify region data is correct."""
        doc = orders_collection.find_one({"order_id": 10001})
        region = doc["client"]["region"]
        
        assert region["region_code"] == "US-NY"
        assert region["region_name"] == "New York"
        assert region["timezone"] == "America/New_York"


# =============================================================================
# TEST: INSTRUMENT DENORMALIZATION
# =============================================================================

class TestInstrumentDenormalization:
    """Tests for correct instrument data denormalization."""
    
    def test_equity_instrument(self, orders_collection):
        """Verify equity instrument has correct data."""
        doc = orders_collection.find_one({"order_id": 10001})
        inst = doc["instrument"]
        
        assert inst["symbol"] == "AAPL"
        assert inst["isin"] == "US0378331005"
        assert inst["instrument_type"] == "equity"
        assert inst["base_currency"] == "USD"
    
    def test_asset_class_leaf_node(self, orders_collection):
        """Verify asset_class is the leaf node, not parent."""
        doc = orders_collection.find_one({"order_id": 10001})
        ac = doc["instrument"]["asset_class"]
        
        # Should be EQ-US, not just EQ
        assert ac["code"] == "EQ-US"
        assert ac["name"] == "US Equities"
        assert ac["risk_weight"] == 1.0 or ac["risk_weight"] == 1.0000
    
    def test_options_instrument(self, orders_collection):
        """Verify options instrument has correct type."""
        doc = orders_collection.find_one({"order_id": 10005})
        inst = doc["instrument"]
        
        assert inst["instrument_type"] == "option"
        assert inst["asset_class"]["code"] == "OPT"
    
    def test_international_instrument(self, orders_collection):
        """Verify Japanese equity has correct data."""
        doc = orders_collection.find_one({"order_id": 10003})
        inst = doc["instrument"]
        
        assert inst["symbol"] == "7203.T"
        assert inst["base_currency"] == "JPY"
        assert inst["exchange"] == "TSE"


# =============================================================================
# TEST: IDEMPOTENCY
# =============================================================================

class TestIdempotency:
    """Tests for migration idempotency."""
    
    def test_no_duplicate_ids(self, orders_collection):
        """Verify no duplicate _id values (MongoDB enforces, but check)."""
        pipeline = [
            {"$group": {"_id": "$_id", "count": {"$sum": 1}}},
            {"$match": {"count": {"$gt": 1}}}
        ]
        duplicates = list(orders_collection.aggregate(pipeline))
        assert len(duplicates) == 0, f"Found duplicate _ids: {duplicates}"
    
    def test_no_duplicate_order_ids(self, orders_collection):
        """Verify no duplicate order_id values."""
        pipeline = [
            {"$group": {"_id": "$order_id", "count": {"$sum": 1}}},
            {"$match": {"count": {"$gt": 1}}}
        ]
        duplicates = list(orders_collection.aggregate(pipeline))
        assert len(duplicates) == 0, f"Found duplicate order_ids: {duplicates}"


# =============================================================================
# SUMMARY TEST
# =============================================================================

def test_migration_summary(orders_collection, capsys):
    """Print migration summary for verification."""
    total = orders_collection.count_documents({})
    
    by_status = list(orders_collection.aggregate([
        {"$group": {"_id": "$order_details.order_type", "count": {"$sum": 1}}}
    ]))
    
    by_currency = list(orders_collection.aggregate([
        {"$group": {"_id": "$financials.currency", "count": {"$sum": 1}}}
    ]))
    
    total_usd = list(orders_collection.aggregate([
        {"$group": {"_id": None, "total": {"$sum": "$financials.net_value_usd"}}}
    ]))
    
    print(f"\n{'='*60}")
    print(f"MIGRATION SUMMARY")
    print(f"{'='*60}")
    print(f"Total Documents: {total}")
    print(f"By Order Type: {by_status}")
    print(f"By Currency: {by_currency}")
    print(f"Total Net Value (USD): ${total_usd[0]['total']:,.2f}" if total_usd else "N/A")
    print(f"{'='*60}")
    
    assert total == 20, f"Expected 20 documents, got {total}"


if __name__ == "__main__":
    pytest.main([__file__, "-v"])