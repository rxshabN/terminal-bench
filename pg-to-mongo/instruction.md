# Instruction

## Environment

- **Source:** Local PostgreSQL (Database: `chinook`, User: `postgres`, Pass: `password`).
- **Target:** Local MongoDB (Database: `customer_data`, Collection: `customers`).
- **Tools:** Python 3, `psycopg2-binary`, `pymongo` are installed.

## Task

To migrate the data from PostgreSQl to MongoDB, currently the customer data is scattered across `Customer`, `Invoice`, `InvoiceLine`, and `Employee` tables. In MongoDB, we want a **single document per customer** that contains everything we know about them.

## Target Schema

Each document in `customer_data` must have this structure.

```json
{
  "_id": "Integer",
  "full_name": "String",
  "company": "String",
  "contact": {
    "email": "String",
    "phone": "String",
    "address": "String",
    "city": "String",
    "country": "String"
  },
  "support_rep": "String",
  "lifetime_value": "Float",
  "invoice_count": "Integer",

  "invoices": [
    {
      "invoice_id": "Integer",
      "date": "ISODate",
      "billing_country": "String",
      "total": "Float",
      "lines_count": "Integer"
    }
  ]
}
```

## Business Rules

- **Field Mapping:**
  - `full_name`: Concatenate `FirstName` + " " + `LastName`.
  - `support_rep`: Resolve `SupportRepId` to the Employee's full name (`FirstName` + " " + `LastName`). Do not store the ID.
  - `invoice_count`: Count the number of invoices for the customer.
  - `date`: Convert SQL Timestamps to native MongoDB Date objects (not strings).

- **Calculations:**
  - `lifetime_value`: Sum the `Total` field of all invoices for the customer. Round to 2 decimal places.
  - `lines_count`: For each invoice, count rows in the `InvoiceLine` table for that `InvoiceId`.

- **Data Types:**
  - Store currency values as float (Double).
  - Preserve `null` for missing optional fields like `Company`.

- **Encoding:**
 - Configure your PostgreSQL connection to use UTF-8 encoding.
