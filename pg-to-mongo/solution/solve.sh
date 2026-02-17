#!/bin/bash

# 1. Start DBs
service postgresql start
mongod --fork --logpath /var/log/mongod.log
sleep 5

# 2. Generate Python Solution
cat << 'EOF' > solution.py
import psycopg2
import psycopg2.extras
from pymongo import MongoClient
from datetime import datetime

# Connect
pg = psycopg2.connect(dbname="chinook", user="postgres", password="password", host="localhost")
# EXPLICITLY SET ENCODING to fix the "Luís" -> "Lus" issue
pg.set_client_encoding('UTF8')

mongo = MongoClient("mongodb://localhost:27017/")
db = mongo.customer_data
collection = db.customers
collection.delete_many({}) # Clean slate

# 1. Cache Employees (Support Reps) for Denormalization
cur = pg.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
cur.execute('SELECT "EmployeeId", "FirstName", "LastName" FROM "Employee"')
employees = {row['EmployeeId']: f"{row['FirstName']} {row['LastName']}" for row in cur.fetchall()}

# 2. Get All Customers
cur.execute('SELECT * FROM "Customer"')
customers = cur.fetchall()

count = 0
for cust in customers:
    cust_id = cust['CustomerId']
    
    # 3. Get Invoices for this Customer
    cur.execute('SELECT * FROM "Invoice" WHERE "CustomerId" = %s', (cust_id,))
    invoices = cur.fetchall()
    
    invoice_list = []
    total_ltv = 0.0
    
    for inv in invoices:
        # Calculate totals
        inv_total = float(inv['Total'])
        total_ltv += inv_total
        
        # Count lines (Proof of Join)
        cur.execute('SELECT COUNT(*) as cnt FROM "InvoiceLine" WHERE "InvoiceId" = %s', (inv['InvoiceId'],))
        line_count = cur.fetchone()['cnt']
        
        invoice_list.append({
            "invoice_id": inv['InvoiceId'],
            "date": inv['InvoiceDate'], 
            "billing_country": inv['BillingCountry'],
            "total": inv_total,
            "lines_count": line_count
        })

    # 4. Resolve Support Rep Name
    rep_name = employees.get(cust['SupportRepId'])

    # 5. Construct Document
    doc = {
        "_id": cust_id,
        "full_name": f"{cust['FirstName']} {cust['LastName']}",
        "company": cust['Company'],
        "contact": {
            "email": cust['Email'],
            "phone": cust['Phone'],
            "address": cust['Address'],
            "city": cust['City'],
            "country": cust['Country']
        },
        "support_rep": rep_name,
        "lifetime_value": round(total_ltv, 2),
        "invoice_count": len(invoice_list),
        "invoices": invoice_list
    }
    
    collection.insert_one(doc)
    count += 1

print(f"Migrated {count} customers.")
pg.close()
mongo.close()
EOF

# 3. Run Solution
python3 solution.py