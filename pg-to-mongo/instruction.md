# Enterprise Trading Platform: Order Data Migration

## Background

You are a senior data engineer at a quantitative trading firm undergoing a critical system modernization initiative. The legacy PostgreSQL-based order management system (OMS), which has been operational for 12+ years, must be partially migrated to MongoDB to support new real-time analytics dashboards and regulatory reporting requirements.

**This is a production-critical migration.** The downstream systems consuming this data include:
- Real-time P&L dashboards (tolerance: ±$0.01 per order)
- Regulatory trade reporting (MiFID II, CAT compliance)
- Risk management systems
- Client-facing trade confirmations

## Database Connections

| System | Host | Port | Credentials | Database |
|--------|------|------|-------------|----------|
| PostgreSQL | localhost | 5432 | User: `postgres`, Password: `password` | `trading_platform` |
| MongoDB | localhost | 27017 | No authentication | Database: `trading_analytics`, Collection: `executed_orders` |

## Migration Scope

Migrate **executed orders only** from the PostgreSQL `orders` table to MongoDB. An order is considered "executed" if it meets ALL of the following criteria:

1. `order_status` is one of: `'filled'`, `'partially_filled'`, or `'cancelled'` (but only if `filled_quantity > 0`)
2. `compliance_status` is NOT `'rejected'`
3. The order is NOT from a client whose `account_status` is `'closed'` (check via `trading_accounts` → `clients`)
4. The order's `_legacy_migrated` flag is `false` (already-migrated orders should be skipped)

**Important:** Orders with status `'cancelled'` that have `filled_quantity = 0` should NOT be migrated.

## Target Document Schema

Each migrated order MUST conform to this exact MongoDB document structure:

```json
{
  "_id": "<order_reference>",
  "order_id": 10001,
  "external_reference": "<external_order_id or null>",
  
  "client": {
    "client_id": 1001,
    "client_code": "INST-001",
    "legal_name": "Blackrock Capital Partners LP",
    "client_type": "institutional",
    "tier": {
      "tier_code": "INST_PRIME",
      "tier_name": "Institutional Prime",
      "commission_rate": 0.00035
    },
    "region": {
      "region_code": "US-NY",
      "region_name": "New York",
      "timezone": "America/New_York"
    },
    "risk_rating": "AAA",
    "kyc_verified": true
  },
  
  "account": {
    "account_number": "BRC-MAIN-001",
    "account_type": "corporate",
    "account_name": "Blackrock Main Trading",
    "margin_enabled": true
  },
  
  "instrument": {
    "instrument_id": 1,
    "symbol": "AAPL",
    "isin": "US0378331005",
    "instrument_name": "Apple Inc",
    "instrument_type": "equity",
    "asset_class": {
      "code": "EQ-US",
      "name": "US Equities",
      "risk_weight": 1.0
    },
    "exchange": "NASDAQ",
    "base_currency": "USD"
  },
  
  "order_details": {
    "order_type": "market",
    "side": "buy",
    "time_in_force": "day",
    "quantity": {
      "ordered": 5000.0,
      "filled": 5000.0,
      "remaining": 0.0,
      "fill_rate": 1.0
    },
    "prices": {
      "limit_price": null,
      "stop_price": null,
      "avg_fill_price": 227.352
    },
    "algo_strategy": null,
    "execution_instructions": {"allow_premarket": false}
  },
  
  "financials": {
    "currency": "USD",
    "exchange_rate_to_usd": 1.0,
    "gross_value": 1136760.0,
    "commission": 397.87,
    "fees": 0.91,
    "taxes": 0.0,
    "net_value": 1137157.87,
    "net_value_usd": 1137157.87
  },
  
  "compliance": {
    "status": "approved",
    "notes": null,
    "approved_by": null,
    "alerts": []
  },
  
  "execution_summary": {
    "execution_count": 1,
    "venues": ["NASDAQ"],
    "counterparties": ["NASDAQ_MM"],
    "first_fill_at": "2024-11-15T09:30:16.000Z",
    "last_fill_at": "2024-11-15T09:30:16.000Z",
    "executions": [
      {
        "execution_reference": "EXE-2024-1115-00001",
        "quantity": 5000.0,
        "price": 227.352,
        "gross_amount": 1136760.0,
        "venue": "NASDAQ",
        "counterparty": "NASDAQ_MM",
        "liquidity": "R",
        "executed_at": "2024-11-15T09:30:16.000Z"
      }
    ]
  },
  
  "timestamps": {
    "placed_at": "2024-11-15T09:30:15.000Z",
    "acknowledged_at": "2024-11-15T09:30:15.000Z",
    "completed_at": "2024-11-15T09:30:16.000Z",
    "settlement_date": "2024-11-18"
  },
  
  "routing": {
    "source": "fix",
    "routed_to": "NASDAQ",
    "trader_id": "jwong"
  },
  
  "parent_order_reference": null,
  
  "metadata": {
    "migrated_at": "<ISO timestamp of migration>",
    "source_system": "trading_platform",
    "urgency": "high",
    "desk": "equity"
  }
}
```

## Critical Business Rules

### 1. Financial Calculations (MUST be exact)

**Gross Value Calculation:**
- For standard orders: `filled_quantity × avg_fill_price`
- For options: `filled_quantity × avg_fill_price × contract_size` (contract_size from instruments table)
- For futures: `filled_quantity × avg_fill_price × contract_size`

**Net Value Calculation:**
- Buy orders: `gross_value + commission + fees + taxes`
- Sell orders: `gross_value - commission - fees - taxes`

**Net Value in USD:**
- Apply `exchange_rate_to_usd` from the order
- Formula: `net_value × exchange_rate_to_usd`
- Round to 2 decimal places

**Fill Rate:**
- `filled_quantity / quantity`
- Round to 4 decimal places

### 2. Regional Tax Handling

For orders where the client's region has a non-NULL `tax_rate`, verify that the `tax_amount` on the order is approximately correct:
- Expected tax = `gross_value × region.tax_rate`
- If the stored `tax_amount` differs by more than 5% from expected, add a flag `"tax_discrepancy": true` to the document's metadata

### 3. Currency Handling

Orders can be in different currencies (USD, GBP, EUR, JPY, etc.):
- Always store original currency amounts in `financials`
- Calculate and store USD equivalent in `net_value_usd`
- Use the `exchange_rate_to_usd` from the order record
- For JPY orders, be careful with decimal precision (JPY has no decimal places for display but calculations should maintain precision)

### 4. Execution Aggregation

The `execution_summary` must aggregate data from the `executions` table:
- `execution_count`: Total number of fills (exclude busted trades where `execution_type = 'bust'`)
- `venues`: Unique list of execution venues
- `counterparties`: Unique list of counterparties
- `executions` array: Include all non-busted executions with their details

### 5. Compliance Alerts Denormalization

For each order, query the `compliance_alerts` table and include matching alerts in the `compliance.alerts` array:
```json
{
  "alert_type": "large_order",
  "severity": "info", 
  "description": "Order value exceeds $10M threshold",
  "resolution_status": "resolved",
  "resolved_at": "2024-11-15T09:29:00.000Z"
}
```

### 6. Hierarchical Order Handling

For orders with a `parent_order_id`:
- Set `parent_order_reference` to the parent order's `order_reference`
- If the parent order is also being migrated, ensure referential integrity

### 7. Asset Class Hierarchy

The `asset_class` in the instrument should show the LEAF node (most specific), not the parent:
- Look up `asset_class_id` on the instrument
- Include `code`, `name`, and `risk_weight`
- Do NOT traverse up to parent classes

### 8. Client Tier Denormalization

The commission rate in `client.tier.commission_rate` must reflect the EFFECTIVE rate:
- Start with `base_commission_rate` from `client_tiers`
- If the order's `gross_value` exceeds `volume_discount_threshold`, use `volume_discount_rate` instead

### 9. Metadata Handling

- The `metadata` field from the source order contains JSONB data
- Merge these key-value pairs into the target document's `metadata` object
- Always add `migrated_at` (ISO timestamp) and `source_system` ("trading_platform")

### 10. NULL Handling

- Fields that are NULL in Postgres should be `null` in MongoDB (not omitted)
- JSONB fields that are NULL should result in empty objects `{}` where an object is expected
- Arrays with no data should be empty arrays `[]`

## Edge Cases You MUST Handle

1. **Merged Clients**: If a client has `merged_into_client_id` set, use the data from the merged-into client but flag it in metadata as `"client_merged": true`

2. **Expired Options/Futures**: Instruments with `expiry_date` in the past should include `"instrument_expired": true` in metadata

3. **Delisted Securities**: Instruments where `is_active = false` should include `"instrument_delisted": true` in metadata

4. **Multi-Currency Executions**: Some orders may have executions in different currencies than the order - use the order's currency, not execution's

5. **Zero Commission Orders**: Market makers (tier_code = 'MARKET_MAKER') may have near-zero commissions - this is valid

6. **Partial Fills with Cancellation**: Orders with status 'cancelled' but `filled_quantity > 0` should be migrated with their partial execution data

7. **Missing Exchange Rates**: If `exchange_rate_to_usd` is NULL, calculate it from the `exchange_rates` table using the order's `placed_at` date and currency

## Validation Requirements

After migration, the following invariants must hold:

1. **Document Count**: Number of documents = Number of qualifying orders (not more, not less)

2. **Financial Accuracy**: For each document, verify:
   - `gross_value` matches sum of execution gross amounts (within $0.01)
   - `net_value_usd` is correctly converted

3. **Referential Integrity**: All `parent_order_reference` values must point to existing documents OR be null

4. **Required Fields**: No required field should be missing or have invalid type

5. **Timestamp Format**: All timestamps must be ISO 8601 format with timezone (Z suffix for UTC)

## Non-Functional Requirements

- The migration script should be idempotent (safe to re-run)
- Use bulk operations where possible for performance
- Log progress and any anomalies encountered
- Handle database connection failures gracefully

## Deliverable

Create a Python script that:
1. Connects to both PostgreSQL and MongoDB
2. Extracts qualifying orders with all required joins
3. Transforms data according to the schema and business rules
4. Loads into MongoDB with proper error handling
5. Produces a summary of migrated records

The script should be executable as: `python3 solution.py`