import pytest
from pymongo import MongoClient
from datetime import datetime

@pytest.fixture(scope="module")
def db():
    client = MongoClient("mongodb://localhost:27017/")
    if "customer_data" not in client.list_database_names():
        pytest.fail("CRITICAL")
    return client.customer_data.customers

def test_01_customer_count(db):
    count = db.count_documents({})
    assert count == 59, f"FAIL"

def test_02_customer_integrity(db):
    doc = db.find_one({"_id": 1})
    assert doc, "FAIL"
    assert doc['full_name'] == "Luís Gonçalves", f"FAIL"
    assert doc['contact']['country'] == "Brazil", "FAIL"

def test_03_support_rep_logic(db):
    doc = db.find_one({"_id": 1})
    assert isinstance(doc['support_rep'], str), "FAIL"
    assert doc['support_rep'] == "Jane Peacock", f"FAIL"

def test_04_schema_completeness(db):
    doc = db.find_one({"_id": 1})
    contact = doc['contact']
    assert "email" in contact, "FAIL"
    assert "phone" in contact, "FAIL"
    assert "address" in contact, "FAIL"
    assert "city" in contact, "FAIL"
    assert "company" in doc, "FAIL"

def test_05_financial_checksum(db):
    pipeline = [{"$group": {"_id": None, "total": {"$sum": "$lifetime_value"}}}]
    res = list(db.aggregate(pipeline))
    
    assert res, "FAIL"
    total = res[0]['total']
    print(f"\n[AUDIT] Total LTV Migrated: ${total:,.2f}")
    
    assert 2328.0 < total < 2329.0, \
        f"FAIL"

def test_06_invoice_structure(db):
    doc = db.find_one({"_id": 1})
    invoices = doc.get('invoices')
    
    assert isinstance(invoices, list), "FAIL"
    assert len(invoices) == 7, f"FAIL"
    
    assert doc['invoice_count'] == 7, f"FAIL"

    inv = invoices[0]
    required_inv_keys = ["invoice_id", "date", "billing_country", "total", "lines_count"]
    for key in required_inv_keys:
        assert key in inv, f"FAIL"

    assert isinstance(inv['date'], datetime), "FAIL"
    assert isinstance(inv['total'], float), "FAIL"
    assert isinstance(inv['lines_count'], int), "FAIL"
    assert inv['lines_count'] > 0, "FAIL"