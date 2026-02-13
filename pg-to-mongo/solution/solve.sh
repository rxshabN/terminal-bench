#!/bin/bash

service postgresql start
mongod --fork --logpath /var/log/mongod.log

sleep 5

cat << 'MIGRATION_SCRIPT' > /tmp/migration_solution.py
#!/usr/bin/env python3

import psycopg2
import psycopg2.extras
from pymongo import MongoClient
from datetime import datetime, date
from decimal import Decimal
import json

def format_timestamp(ts):
    if ts is None: return None
    if isinstance(ts, datetime):
        return ts.strftime('%Y-%m-%dT%H:%M:%S.000Z')
    return None

def format_date(d):
    if d is None: return None
    if isinstance(d, date):
        return d.strftime('%Y-%m-%d')
    return None

def parse_json_field(val):
    if isinstance(val, dict): return val
    if isinstance(val, str):
        try: return json.loads(val)
        except: return {}
    return {}

class TradingMigration:
    def __init__(self):
        self.pg_conn = psycopg2.connect(dbname="trading_platform", user="postgres", password="password", host="localhost")
        self.mongo_client = MongoClient("mongodb://localhost:27017/")
        self.db = self.mongo_client.trading_analytics
        self.collection = self.db.executed_orders
        self.collection.delete_many({})
        self.caches = {}

    def load_caches(self):
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        
        # 1. Load Standard Tables
        # Note: 'clients' is EXCLUDED here because we need special handling for history
        tables = [
            ("regions", "region_id"), 
            ("client_tiers", "tier_id"),
            ("asset_classes", "asset_class_id"), 
            ("trading_accounts", "account_id"), 
            ("instruments", "instrument_id"),
            ("orders", "order_id")
        ]
        
        for table, key in tables:
            cur.execute(f"SELECT * FROM {table}")
            self.caches[table] = {row[key]: dict(row) for row in cur.fetchall()}
            
        # 2. CHALLENGE #2: Load Clients grouped by Client Code (SCD Type 2)
        # We store a list of versions for each code: {'INST-001': [row_v1, row_v2]}
        self.caches['clients_history'] = {}
        cur.execute("SELECT * FROM clients")
        for row in cur.fetchall():
            code = row['client_code']
            if code not in self.caches['clients_history']:
                self.caches['clients_history'][code] = []
            self.caches['clients_history'][code].append(dict(row))
            
        cur.close()

    def get_client_at_time(self, client_code, order_timestamp):
        """
        CHALLENGE #2: Temporal Join Logic.
        Finds the client row where valid_from <= order_time < valid_to
        """
        versions = self.caches['clients_history'].get(client_code, [])
        for v in versions:
            start = v['valid_from']
            end = v['valid_to']
            
            # Check if order happened after start date
            if order_timestamp >= start:
                # Check if order happened before end date (or if end date is null/active)
                if end is None or order_timestamp < end:
                    return v
        return None

    def get_executions(self, order_id):
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        cur.execute("SELECT * FROM executions WHERE order_id = %s AND execution_type != 'bust'", (order_id,))
        return cur.fetchall()

    def get_alerts(self, order_id):
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        cur.execute("SELECT alert_type as type, severity, resolution_status, resolved_at FROM compliance_alerts WHERE order_id = %s", (order_id,))
        return cur.fetchall()

    def transform_order(self, order):
        # --- CHALLENGE #2: RESOLVE CLIENT HISTORY ---
        account = self.caches['trading_accounts'].get(order['account_id'])
        if not account: return None # Should filter out, but good safety
        
        # Link is now Account -> Client Code (String) -> Client History List
        client_code = account['client_code']
        # We must look up the client version ACTIVE at the moment the order was placed
        client = self.get_client_at_time(client_code, order['placed_at'])
        
        if not client: return None
        if client.get('account_status') == 'closed': return None
        
        # Resolve joins using the correct client version
        tier = self.caches['client_tiers'].get(client['tier_id'], {})
        region = self.caches['regions'].get(client['region_id'], {})
        
        instrument = self.caches['instruments'].get(order['instrument_id'], {})
        asset_class = self.caches['asset_classes'].get(instrument.get('asset_class_id'), {})

        # --- FINANCIAL CALCS ---
        qty = float(order['quantity'])
        filled = float(order['filled_quantity'])
        price = float(order['avg_fill_price'] or 0)
        
        # --- CHALLENGE #1: POLYMORPHIC JSON PARSING ---
        # Parse attributes for contract size
        attrs = instrument.get('attributes')
        if isinstance(attrs, str):
            try: attrs = json.loads(attrs)
            except: attrs = {}
        elif not isinstance(attrs, dict):
            attrs = {}

        is_derivative = instrument.get('instrument_type') in ('option', 'future')
        
        if is_derivative:
            multiplier = float(attrs.get('contract_size', 1.0))
        else:
            multiplier = 1.0
            
        gross_value = filled * price * multiplier

        comm = float(order['commission_amount'] or 0)
        fees = float(order['fee_amount'] or 0)
        tax = float(order['tax_amount'] or 0)
        
        if order['side'] in ('buy', 'buy_to_cover'):
            net_value = gross_value + comm + fees + tax
        else:
            net_value = gross_value - comm - fees - tax
            
        rate = float(order['exchange_rate_to_usd'] or 1.0)
        net_value_usd = round(net_value * rate, 2)
        
        # Aggregations
        execs = self.get_executions(order['order_id'])
        alerts = self.get_alerts(order['order_id'])
        
        parent_ref = None
        if order['parent_order_id']:
            parent = self.caches['orders'].get(order['parent_order_id'])
            parent_ref = parent['order_reference'] if parent else None
        
        # Construct Document
        return {
            "_id": order['order_reference'],
            "order_id": order['order_id'],
            "external_reference": order['external_order_id'],
            
            "client": {
                "client_id": client.get('client_id'),
                "legal_name": client.get('legal_name'),
                "code": client.get('client_code'),
                "type": client.get('client_type'),
                "tier": {
                    "code": tier.get('tier_code'),
                    "name": tier.get('tier_name'),
                    "commission_rate": float(tier.get('base_commission_rate', 0))
                },
                "region": {
                    "code": region.get('region_code'),
                    "name": region.get('region_name'),
                    "timezone": region.get('timezone')
                },
                "risk_rating": client.get('risk_rating'),
                "kyc_verified": client.get('kyc_verified')
            },
            
            "account": {
                "number": account.get('account_number'),
                "type": account.get('account_type'),
                "name": account.get('account_name'),
                "margin_enabled": account.get('margin_enabled')
            },
            
            "instrument": {
                "symbol": instrument.get('symbol'),
                "type": instrument.get('instrument_type'),
                "exchange": instrument.get('exchange_code'),
                "base_currency": instrument.get('currency_code'),
                "asset_class": {
                    "code": asset_class.get('asset_class_code'),
                    "name": asset_class.get('asset_class_name'),
                    "risk_weight": float(asset_class.get('risk_weight', 1.0))
                }
            },
            
            "financials": {
                "currency": order['currency_code'],
                "gross_value": gross_value,
                "net_value": net_value,
                "net_value_usd": net_value_usd,
                "exchange_rate": rate
            },
            
            "execution_summary": {
                "count": len(execs),
                "venues": list(set(e['execution_venue'] for e in execs if e['execution_venue'])),
                "total_filled": sum(float(e['quantity']) for e in execs),
                "executions": [dict(e) for e in execs] 
            },
            
            "compliance": {
                "status": order['compliance_status'],
                "notes": order['compliance_notes'],
                "approved_by": order['approved_by'],
                "alerts": [{
                    "type": a['type'], 
                    "severity": a['severity'], 
                    "resolution_status": a['resolution_status'],
                    "resolved_at": format_timestamp(a['resolved_at'])
                } for a in alerts]
            },
            
            "timestamps": {
                "placed_at": format_timestamp(order['placed_at']),
                "acknowledged_at": format_timestamp(order['acknowledged_at']),
                "completed_at": format_timestamp(order['completed_at']),
                "settlement_date": format_date(order['settlement_date'])
            },
            
            "routing": {
                "source": order['order_source'],
                "routed_to": order['routed_to'],
                "trader_id": order['trader_id']
            },
            
            "parent_order_reference": parent_ref,
            
            "order_details": {
                "order_type": order['order_type'],
                "side": order['side'],
                "time_in_force": order['time_in_force'],
                "algo_strategy": order['algo_strategy'],
                "execution_instructions": parse_json_field(order['execution_instructions']),
                "quantity": {
                    "ordered": float(order['quantity']),
                    "filled": filled,
                    "remaining": float(order['remaining_quantity'] or 0),
                    "fill_rate": round(filled / qty, 4) if qty > 0 else 0.0
                },
                "prices": {
                    "limit_price": float(order['limit_price']) if order['limit_price'] else None,
                    "stop_price": float(order['stop_price']) if order['stop_price'] else None,
                    "avg_fill_price": float(order['avg_fill_price']) if order['avg_fill_price'] else None
                }
            },
            "metadata": {
                "migrated_at": datetime.utcnow().strftime('%Y-%m-%dT%H:%M:%S.000Z'),
                "source_system": "trading_platform",
                **(order['metadata'] or {}) if order['metadata'] else {}
            }
        }

    def run(self):
        print("Starting Migration...")
        self.load_caches()
        
        cur = self.pg_conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
        cur.execute("""
            SELECT * FROM orders 
            WHERE 
                (order_status IN ('filled', 'partially_filled') 
                 OR (order_status = 'cancelled' AND filled_quantity > 0))
            AND COALESCE(compliance_status, '') != 'rejected'
            AND _legacy_migrated = false
        """)
        orders = cur.fetchall()
        cur.close()
        
        count = 0
        for o in orders:
            doc = self.transform_order(o)
            if doc:
                self.collection.insert_one(doc)
                count += 1
                
        print(f"Migration Complete. {count} orders migrated.")
        print(f"MongoDB Document Count: {self.collection.count_documents({})}")

if __name__ == "__main__":
    TradingMigration().run()
MIGRATION_SCRIPT

python3 /tmp/migration_solution.py