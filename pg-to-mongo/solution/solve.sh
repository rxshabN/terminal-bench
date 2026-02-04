#!/bin/bash

# =============================================================================
# Oracle Solution for PostgreSQL to MongoDB Trading Platform Migration
# =============================================================================

# 1. Start the databases
service postgresql start
mongod --fork --logpath /var/log/mongod.log

# 2. Wait for databases to be ready
sleep 5

# 3. Create and run the migration solution
cat << 'MIGRATION_SCRIPT' > /tmp/migration_solution.py
#!/usr/bin/env python3
"""
Enterprise Trading Platform Order Migration
Migrates executed orders from PostgreSQL to MongoDB with complex denormalization.
"""

import psycopg2
import psycopg2.extras
from pymongo import MongoClient
from datetime import datetime, date
from decimal import Decimal
import json

def decimal_to_float(obj):
    """Convert Decimal to float for JSON serialization."""
    if isinstance(obj, Decimal):
        return float(obj)
    raise TypeError(f"Object of type {type(obj)} is not JSON serializable")

def format_timestamp(ts):
    """Format timestamp to ISO 8601 with Z suffix."""
    if ts is None:
        return None
    if isinstance(ts, datetime):
        return ts.strftime('%Y-%m-%dT%H:%M:%S.000Z')
    return None

def format_date(d):
    """Format date to YYYY-MM-DD string."""
    if d is None:
        return None
    if isinstance(d, date):
        return d.strftime('%Y-%m-%d')
    return None

class TradingMigration:
    def __init__(self):
        # Connect to PostgreSQL
        self.pg_conn = psycopg2.connect(
            dbname="trading_platform",
            user="postgres",
            password="password",
            host="localhost"
        )
        self.pg_conn.autocommit = True
        
        # Connect to MongoDB
        self.mongo_client = MongoClient("mongodb://localhost:27017/")
        self.mongo_db = self.mongo_client.trading_analytics
        self.orders_collection = self.mongo_db.executed_orders
        
        # Clear existing data for idempotency
        self.orders_collection.delete_many({})
        
        # Cache for lookups
        self.client_cache = {}
        self.account_cache = {}
        self.instrument_cache = {}
        self.tier_cache = {}
        self.region_cache = {}
        self.asset_class_cache = {}
        self.order_ref_cache = {}  # order_id -> order_reference
        
    def load_caches(self):
        """Pre-load lookup data into caches."""
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        
        # Load regions
        cur.execute("SELECT * FROM regions")
        for row in cur.fetchall():
            self.region_cache[row['region_id']] = dict(row)
        
        # Load client tiers
        cur.execute("SELECT * FROM client_tiers")
        for row in cur.fetchall():
            self.tier_cache[row['tier_id']] = dict(row)
        
        # Load asset classes
        cur.execute("SELECT * FROM asset_classes")
        for row in cur.fetchall():
            self.asset_class_cache[row['asset_class_id']] = dict(row)
        
        # Load clients
        cur.execute("SELECT * FROM clients")
        for row in cur.fetchall():
            self.client_cache[row['client_id']] = dict(row)
        
        # Load trading accounts
        cur.execute("SELECT * FROM trading_accounts")
        for row in cur.fetchall():
            self.account_cache[row['account_id']] = dict(row)
        
        # Load instruments
        cur.execute("SELECT * FROM instruments")
        for row in cur.fetchall():
            self.instrument_cache[row['instrument_id']] = dict(row)
        
        # Load order references for parent lookup
        cur.execute("SELECT order_id, order_reference FROM orders")
        for row in cur.fetchall():
            self.order_ref_cache[row['order_id']] = row['order_reference']
        
        cur.close()
    
    def get_qualifying_orders(self):
        """
        Get orders that qualify for migration:
        1. Status is 'filled', 'partially_filled', or ('cancelled' with filled_quantity > 0)
        2. compliance_status != 'rejected' (or is NULL)
        3. Client is not closed (if client exists)
        4. _legacy_migrated = false
        """
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)

        query = """
            SELECT o.*
            FROM orders o
            LEFT JOIN trading_accounts ta ON o.account_id = ta.account_id
            LEFT JOIN clients c ON ta.client_id = c.client_id
            WHERE (
                o.order_status IN ('filled', 'partially_filled')
                OR (o.order_status = 'cancelled' AND o.filled_quantity > 0)
            )
            AND (o.compliance_status IS NULL OR o.compliance_status != 'rejected')
            AND (c.account_status IS NULL OR c.account_status != 'closed')
            AND o._legacy_migrated = false
            ORDER BY o.order_id
        """

        cur.execute(query)
        orders = cur.fetchall()
        cur.close()
        return orders
    
    def get_executions(self, order_id):
        """Get all non-busted executions for an order."""
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        cur.execute("""
            SELECT * FROM executions 
            WHERE order_id = %s AND execution_type != 'bust'
            ORDER BY executed_at
        """, (order_id,))
        executions = cur.fetchall()
        cur.close()
        return executions
    
    def get_compliance_alerts(self, order_id):
        """Get compliance alerts for an order."""
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        cur.execute("""
            SELECT alert_type, severity, description, resolution_status, resolved_at
            FROM compliance_alerts
            WHERE order_id = %s
        """, (order_id,))
        alerts = cur.fetchall()
        cur.close()
        return alerts
    
    def build_client_object(self, client_id):
        """Build the denormalized client object."""
        client = self.client_cache.get(client_id, {})
        tier = self.tier_cache.get(client.get('tier_id'), {})
        region = self.region_cache.get(client.get('region_id'), {})
        
        return {
            "client_id": client.get('client_id'),
            "client_code": client.get('client_code'),
            "legal_name": client.get('legal_name'),
            "client_type": client.get('client_type'),
            "tier": {
                "tier_code": tier.get('tier_code'),
                "tier_name": tier.get('tier_name'),
                "commission_rate": float(tier.get('base_commission_rate', 0))
            },
            "region": {
                "region_code": region.get('region_code'),
                "region_name": region.get('region_name'),
                "timezone": region.get('timezone')
            },
            "risk_rating": client.get('risk_rating'),
            "kyc_verified": client.get('kyc_verified', False)
        }
    
    def build_account_object(self, account_id):
        """Build the denormalized account object."""
        account = self.account_cache.get(account_id, {})
        
        return {
            "account_number": account.get('account_number'),
            "account_type": account.get('account_type'),
            "account_name": account.get('account_name'),
            "margin_enabled": account.get('margin_enabled', False)
        }
    
    def build_instrument_object(self, instrument_id):
        """Build the denormalized instrument object."""
        instrument = self.instrument_cache.get(instrument_id, {})
        asset_class = self.asset_class_cache.get(instrument.get('asset_class_id'), {})
        
        return {
            "instrument_id": instrument.get('instrument_id'),
            "symbol": instrument.get('symbol'),
            "isin": instrument.get('isin'),
            "instrument_name": instrument.get('instrument_name'),
            "instrument_type": instrument.get('instrument_type'),
            "asset_class": {
                "code": asset_class.get('asset_class_code'),
                "name": asset_class.get('asset_class_name'),
                "risk_weight": float(asset_class.get('risk_weight', 1.0))
            },
            "exchange": instrument.get('exchange_code'),
            "base_currency": instrument.get('currency_code')
        }
    
    def calculate_gross_value(self, order, instrument):
        """
        Calculate gross value based on instrument type:
        - Standard: filled_quantity * avg_fill_price
        - Options: filled_quantity * avg_fill_price * contract_size
        - Futures: filled_quantity * avg_fill_price * contract_size
        """
        filled_qty = float(order.get('filled_quantity', 0))
        avg_price = float(order.get('avg_fill_price', 0))
        
        if avg_price == 0 or filled_qty == 0:
            return 0.0
        
        contract_size = float(instrument.get('contract_size', 1))
        instrument_type = instrument.get('instrument_type', 'equity')
        
        if instrument_type in ('option', 'future'):
            return filled_qty * avg_price * contract_size
        else:
            return filled_qty * avg_price
    
    def calculate_net_value(self, order, gross_value):
        """
        Calculate net value:
        - Buy orders: gross + commission + fees + taxes
        - Sell orders: gross - commission - fees - taxes
        """
        commission = float(order.get('commission_amount', 0) or 0)
        fees = float(order.get('fee_amount', 0) or 0)
        taxes = float(order.get('tax_amount', 0) or 0)
        
        side = order.get('side', 'buy')
        
        if side in ('buy', 'buy_to_cover'):
            return gross_value + commission + fees + taxes
        else:  # sell, short_sell
            return gross_value - commission - fees - taxes
    
    def build_execution_summary(self, order_id):
        """Build execution summary with aggregated data."""
        executions = self.get_executions(order_id)
        
        if not executions:
            return {
                "execution_count": 0,
                "venues": [],
                "counterparties": [],
                "first_fill_at": None,
                "last_fill_at": None,
                "executions": []
            }
        
        venues = list(set(e.get('execution_venue') for e in executions if e.get('execution_venue')))
        counterparties = list(set(e.get('counterparty') for e in executions if e.get('counterparty')))
        
        execution_list = []
        for e in executions:
            execution_list.append({
                "execution_reference": e.get('execution_reference'),
                "quantity": float(e.get('quantity', 0)),
                "price": float(e.get('price', 0)),
                "gross_amount": float(e.get('gross_amount', 0)),
                "venue": e.get('execution_venue'),
                "counterparty": e.get('counterparty'),
                "liquidity": e.get('liquidity_indicator'),
                "executed_at": format_timestamp(e.get('executed_at'))
            })
        
        return {
            "execution_count": len(executions),
            "venues": venues,
            "counterparties": counterparties,
            "first_fill_at": format_timestamp(executions[0].get('executed_at')) if executions else None,
            "last_fill_at": format_timestamp(executions[-1].get('executed_at')) if executions else None,
            "executions": execution_list
        }
    
    def build_compliance_object(self, order):
        """Build compliance object with alerts."""
        alerts = self.get_compliance_alerts(order.get('order_id'))
        
        alert_list = []
        for a in alerts:
            alert_list.append({
                "alert_type": a.get('alert_type'),
                "severity": a.get('severity'),
                "description": a.get('description'),
                "resolution_status": a.get('resolution_status'),
                "resolved_at": format_timestamp(a.get('resolved_at'))
            })
        
        return {
            "status": order.get('compliance_status'),
            "notes": order.get('compliance_notes'),
            "approved_by": order.get('approved_by'),
            "alerts": alert_list
        }
    
    def build_metadata(self, order):
        """Build metadata object merging original metadata with migration info."""
        metadata = {
            "migrated_at": datetime.utcnow().strftime('%Y-%m-%dT%H:%M:%S.000Z'),
            "source_system": "trading_platform"
        }
        
        # Merge original order metadata if it exists
        original_metadata = order.get('metadata')
        if original_metadata and isinstance(original_metadata, dict):
            metadata.update(original_metadata)
        
        return metadata
    
    def transform_order(self, order):
        """Transform a single order into the target MongoDB document format."""
        account = self.account_cache.get(order.get('account_id'), {})
        client_id = account.get('client_id')
        instrument = self.instrument_cache.get(order.get('instrument_id'), {})
        
        # Calculate financial values
        gross_value = self.calculate_gross_value(order, instrument)
        net_value = self.calculate_net_value(order, gross_value)
        exchange_rate = float(order.get('exchange_rate_to_usd', 1) or 1)
        net_value_usd = round(net_value * exchange_rate, 2)
        
        # Calculate fill rate
        ordered_qty = float(order.get('quantity', 0))
        filled_qty = float(order.get('filled_quantity', 0))
        fill_rate = round(filled_qty / ordered_qty, 4) if ordered_qty > 0 else 0.0
        
        # Get parent order reference
        parent_order_id = order.get('parent_order_id')
        parent_order_reference = self.order_ref_cache.get(parent_order_id) if parent_order_id else None
        
        # Parse execution_instructions JSON if it's a string
        exec_instructions = order.get('execution_instructions')
        if isinstance(exec_instructions, str):
            try:
                exec_instructions = json.loads(exec_instructions)
            except:
                exec_instructions = {}
        elif exec_instructions is None:
            exec_instructions = {}
        
        document = {
            "_id": order.get('order_reference'),
            "order_id": order.get('order_id'),
            "external_reference": order.get('external_order_id'),

            "client": self.build_client_object(client_id),
            "account": self.build_account_object(order.get('account_id')),
            "instrument": self.build_instrument_object(order.get('instrument_id')),

            "order_details": {
                "order_type": order.get('order_type'),
                "side": order.get('side'),
                "time_in_force": order.get('time_in_force'),
                "quantity": {
                    "ordered": float(order.get('quantity', 0)),
                    "filled": filled_qty,
                    "remaining": float(order.get('remaining_quantity', 0) or 0),
                    "fill_rate": fill_rate
                },
                "prices": {
                    "limit_price": float(order.get('limit_price')) if order.get('limit_price') else None,
                    "stop_price": float(order.get('stop_price')) if order.get('stop_price') else None,
                    "avg_fill_price": float(order.get('avg_fill_price')) if order.get('avg_fill_price') else None
                },
                "algo_strategy": order.get('algo_strategy'),
                "execution_instructions": exec_instructions
            },
            
            "financials": {
                "currency": order.get('currency_code'),
                "exchange_rate_to_usd": exchange_rate,
                "gross_value": round(gross_value, 2),
                "commission": float(order.get('commission_amount', 0) or 0),
                "fees": float(order.get('fee_amount', 0) or 0),
                "taxes": float(order.get('tax_amount', 0) or 0),
                "net_value": round(net_value, 2),
                "net_value_usd": net_value_usd
            },
            
            "compliance": self.build_compliance_object(order),
            "execution_summary": self.build_execution_summary(order.get('order_id')),
            
            "timestamps": {
                "placed_at": format_timestamp(order.get('placed_at')),
                "acknowledged_at": format_timestamp(order.get('acknowledged_at')),
                "completed_at": format_timestamp(order.get('completed_at')),
                "settlement_date": format_date(order.get('settlement_date'))
            },
            
            "routing": {
                "source": order.get('order_source'),
                "routed_to": order.get('routed_to'),
                "trader_id": order.get('trader_id')
            },
            
            "parent_order_reference": parent_order_reference,
            "metadata": self.build_metadata(order)
        }

        # Make missing client/account visible instead of silently dropping upstream
        if not account:
            document["metadata"]["migration_warnings"] = document["metadata"].get("migration_warnings", [])
            document["metadata"]["migration_warnings"].append("missing_trading_account_row")
        if client_id is None or client_id not in self.client_cache:
            document["metadata"]["migration_warnings"] = document["metadata"].get("migration_warnings", [])
            document["metadata"]["migration_warnings"].append("missing_client_row")

        return document

    def run_migration(self):
        """Execute the full migration."""
        print("Starting Trading Platform Order Migration...")
        print("=" * 60)
        
        # Load lookup caches
        print("Loading lookup tables...")
        self.load_caches()
        
        # Get qualifying orders
        print("Fetching qualifying orders...")
        orders = self.get_qualifying_orders()
        print(f"Found {len(orders)} orders to migrate")
        
        # Transform and insert
        migrated_count = 0
        for order in orders:
            try:
                document = self.transform_order(order)
                self.orders_collection.insert_one(document)
                migrated_count += 1
                print(f"  Migrated order {order.get('order_reference')} (ID: {order.get('order_id')})")
            except Exception as e:
                print(f"  ERROR migrating order {order.get('order_id')}: {e}")
        
        print("=" * 60)
        print(f"Migration complete. {migrated_count} orders migrated.")
        
        # Verification summary
        final_count = self.orders_collection.count_documents({})
        print(f"Final document count in MongoDB: {final_count}")
        
        return migrated_count
    
    def close(self):
        """Close database connections."""
        self.pg_conn.close()
        self.mongo_client.close()


if __name__ == "__main__":
    migration = TradingMigration()
    try:
        migration.run_migration()
    finally:
        migration.close()
MIGRATION_SCRIPT

# Run the migration
python3 /tmp/migration_solution.py

echo "Solution execution completed."