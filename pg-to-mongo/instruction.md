# Instruction

## Environment

- **Source:** Local PostgreSQL instance (database: `trading_platform`, standard credentials).
- **Target:** Local MongoDB instance (database: `trading_analytics`, collection: `executed_orders`).
- **Tools:** Python 3, `psycopg2-binary`, `pymongo` are installed.

## Task

Write a Python script (`/app/solution.py`) to migrate **executed orders** from Postgres to MongoDB. The script must:

1. Migrate only orders that satisfy **ALL** of the following:
   - Order Status is `'filled'`, `'partially_filled'`, or `'cancelled'` (if and only if `filled_quantity > 0`).
   - Compliance Status is **not** `'rejected'`.
   - The associated Client Account is **not** `'closed'`.
   - The `_legacy_migrated` flag is `false`.
   - These criteria yield exactly **20** qualifying orders from the source data.
2. Denormalize the relational data into the Target Schema defined below.
3. Compute financial metrics based on the Business Rules defined below.

## Target Schema

Each document in `executed_orders` must have this structure.

```json
{
  "_id": "String",
  "order_id": "Integer",
  "external_reference": "String or Null",
  "client": {
    "client_id": "Integer",
    "legal_name": "String",
    "code": "String",
    "type": "String",
    "tier": {
      "code": "String",
      "name": "String",
      "commission_rate": "Float"
    },
    "region": {
      "code": "String",
      "name": "String",
      "timezone": "String"
    },
    "risk_rating": "String",
    "kyc_verified": "Boolean"
  },
  "account": {
    "number": "String",
    "type": "String",
    "name": "String",
    "margin_enabled": "Boolean"
  },
  "instrument": {
    "symbol": "String",
    "type": "String",
    "exchange": "String",
    "base_currency": "String",
    "asset_class": {
      "code": "String",
      "name": "String",
      "risk_weight": "Float"
    }
  },
  "financials": {
    "currency": "String",
    "gross_value": "Float",
    "net_value": "Float",
    "net_value_usd": "Float",
    "exchange_rate": "Float"
  },
  "execution_summary": {
    "count": "Integer",
    "venues": ["String"],
    "total_filled": "Float"
  },
  "compliance": {
    "status": "String",
    "notes": "String or Null",
    "approved_by": "String or Null",
    "alerts": [
      {
        "type": "String",
        "severity": "String",
        "resolution_status": "String",
        "resolved_at": "ISODate"
      }
    ]
  },
  "timestamps": {
    "placed_at": "ISODate",
    "acknowledged_at": "ISODate or Null",
    "completed_at": "ISODate or Null",
    "settlement_date": "String"
  },
  "routing": {
    "source": "String",
    "routed_to": "String",
    "trader_id": "String"
  },
  "parent_order_reference": "String or Null",
  "order_details": {
    "order_type": "String",
    "side": "String",
    "time_in_force": "String",
    "algo_strategy": "String or Null",
    "execution_instructions": "Object",
    "quantity": {
      "ordered": "Float",
      "filled": "Float",
      "remaining": "Float",
      "fill_rate": "Float"
    },
    "prices": {
      "limit_price": "Float or Null",
      "stop_price": "Float or Null",
      "avg_fill_price": "Float or Null"
    }
  }
}
```

## Business Rules

- **Financial Precision:**
  - Convert all Postgres `DECIMAL` fields to Python `float`.
  - Round `net_value_usd` to 2 decimal places.
- **Gross Value:**
  - **Standard:** `filled_quantity * avg_fill_price`
  - **Options/Futures:** `filled_quantity * avg_fill_price * contract_size`
- **Net Value:**
  - **Buy:** `Gross + Commission + Fees + Taxes`
  - **Sell:** `Gross - Commission - Fees - Taxes`
- **USD Conversion:**
  - Use `exchange_rate_to_usd` from the order. Default to `1.0` if `NULL`.
- **Hierarchy:**
  - If `parent_order_id` is present, resolve to the parent's `order_reference` and store as `parent_order_reference` at the document root.
- **Execution Aggregation:**
  - Aggregate all non-bust executions (`execution_type != 'bust'`) for each order into the `execution_summary`.
