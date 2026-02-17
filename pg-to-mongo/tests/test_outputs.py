import pytest
from pymongo import MongoClient
from datetime import datetime

@pytest.fixture(scope="module")
def db():
    client = MongoClient("mongodb://localhost:27017/")
    if "customer_data" not in client.list_database_names():
        pytest.fail("CRITICAL: Database 'customer_data' does not exist.")
    return client.customer_data.customers

def test_01_customer_count(db):
    """Chinook has exactly 59 customers."""
    count = db.count_documents({})
    assert count == 59, f"FAIL: Expected 59 customers, found {count}."

def test_02_customer_integrity(db):
    """
    Spot check: Customer 1 is 'Luís Gonçalves'.
    Verifies name concatenation and country mapping.
    """
    doc = db.find_one({"_id": 1})
    assert doc, "FAIL: Customer ID 1 missing."
    assert doc['full_name'] == "Luís Gonçalves", f"FAIL: Name mismatch. Got {doc.get('full_name')}"
    assert doc['contact']['country'] == "Brazil", "FAIL: Country mismatch."

def test_03_support_rep_logic(db):
    """
    Verify SupportRepId was resolved to a string Name.
    Customer 1 is supported by Jane Peacock (EmployeeId 3).
    """
    doc = db.find_one({"_id": 1})
    assert isinstance(doc['support_rep'], str), "FAIL: 'support_rep' should be a String Name, not an ID."
    assert doc['support_rep'] == "Jane Peacock", f"FAIL: Support Rep mismatch. Got {doc.get('support_rep')}"

def test_04_schema_completeness(db):
    """
    Verify ALL contact fields are present, even if null.
    """
    doc = db.find_one({"_id": 1})
    contact = doc['contact']
    assert "email" in contact, "FAIL: Missing contact.email"
    assert "phone" in contact, "FAIL: Missing contact.phone"
    assert "address" in contact, "FAIL: Missing contact.address"
    assert "city" in contact, "FAIL: Missing contact.city"
    assert "company" in doc, "FAIL: Missing root field 'company'"

def test_05_financial_checksum(db):
    """
    Sum of all 'lifetime_value' in Mongo must match Chinook 'Invoice' table sum.
    Known Chinook Total ~2328.60
    """
    pipeline = [{"$group": {"_id": None, "total": {"$sum": "$lifetime_value"}}}]
    res = list(db.aggregate(pipeline))
    
    assert res, "FAIL: Could not aggregate lifetime_value."
    total = res[0]['total']
    print(f"\n[AUDIT] Total LTV Migrated: ${total:,.2f}")
    
    # Allow small float variance
    assert 2328.0 < total < 2329.0, \
        f"FAIL: Financial Checksum mismatch. Expected ~2328.60, got {total}. Did you migrate all invoices?"

def test_06_invoice_structure(db):
    """
    Verify invoice array structure, types, and computed fields.
    Customer 1 has 7 invoices.
    """
    doc = db.find_one({"_id": 1})
    invoices = doc.get('invoices')
    
    assert isinstance(invoices, list), "FAIL: 'invoices' should be a list."
    assert len(invoices) == 7, f"FAIL: Customer 1 should have 7 invoices, found {len(invoices)}."
    
    # Direct check of invoice_count field
    assert doc['invoice_count'] == 7, f"FAIL: 'invoice_count' field ({doc['invoice_count']}) does not match array length."

    # Check Invoice Sub-document
    inv = invoices[0]
    required_inv_keys = ["invoice_id", "date", "billing_country", "total", "lines_count"]
    for key in required_inv_keys:
        assert key in inv, f"FAIL: Invoice missing field '{key}'"

    assert isinstance(inv['date'], datetime), "FAIL: Invoice 'date' is not a native Date object."
    assert isinstance(inv['total'], float), "FAIL: Invoice 'total' should be a float."
    assert isinstance(inv['lines_count'], int), "FAIL: Invoice 'lines_count' should be an integer."
    assert inv['lines_count'] > 0, "FAIL: Invoice lines_count should be > 0."