CREATE TABLE regions (
    region_id SERIAL PRIMARY KEY,
    region_code VARCHAR(10) UNIQUE NOT NULL,
    region_name VARCHAR(100),
    parent_region_id INT REFERENCES regions(region_id),
    tax_rate DECIMAL(6,5),  -- Some NULL due to legacy import issues
    currency_code CHAR(3) DEFAULT 'USD',
    timezone VARCHAR(50),
    is_active BOOLEAN DEFAULT true
);
CREATE TABLE client_tiers (
    tier_id SERIAL PRIMARY KEY,
    tier_code VARCHAR(20) UNIQUE NOT NULL,
    tier_name VARCHAR(50) NOT NULL,
    base_commission_rate DECIMAL(6,5) NOT NULL,  -- e.g., 0.00150 = 0.15%
    volume_discount_threshold DECIMAL(15,2),
    volume_discount_rate DECIMAL(6,5),
    priority_level INT DEFAULT 0
);
CREATE TABLE clients (
    client_id SERIAL PRIMARY KEY,
    client_code VARCHAR(20) UNIQUE NOT NULL,
    legacy_id VARCHAR(30),  -- Old system ID (formats vary: "CLI-001", "2019-ABC", "LEGACY_12345")
    client_type VARCHAR(20) NOT NULL,  -- institutional, retail, market_maker, proprietary
    legal_name VARCHAR(200) NOT NULL,
    trading_name VARCHAR(200),
    email VARCHAR(255),
    tier_id INT REFERENCES client_tiers(tier_id),
    region_id INT REFERENCES regions(region_id),
    account_status VARCHAR(20) DEFAULT 'active',  -- active, suspended, closed, pending_review, restricted
    risk_rating VARCHAR(10),  -- AAA, AA, A, BBB, BB, B, CCC, NR (not rated)
    credit_limit DECIMAL(15,2),
    margin_requirement DECIMAL(5,4),  -- e.g., 0.1000 = 10%
    settlement_days INT DEFAULT 2,  -- T+2 standard
    kyc_verified BOOLEAN DEFAULT false,
    kyc_expiry_date DATE,
    tax_id VARCHAR(50),
    lei_code VARCHAR(20),  -- Legal Entity Identifier
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    closed_at TIMESTAMP,
    merged_into_client_id INT REFERENCES clients(client_id),
    notes TEXT
);
CREATE TABLE client_contacts (
    contact_id SERIAL PRIMARY KEY,
    client_id INT NOT NULL REFERENCES clients(client_id),
    contact_type VARCHAR(30) NOT NULL,  -- primary, billing, compliance, trading, operations
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    email VARCHAR(255),
    phone VARCHAR(50),
    is_authorized_trader BOOLEAN DEFAULT false,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE asset_classes (
    asset_class_id SERIAL PRIMARY KEY,
    asset_class_code VARCHAR(10) UNIQUE NOT NULL,
    asset_class_name VARCHAR(50) NOT NULL,
    parent_class_id INT REFERENCES asset_classes(asset_class_id),
    risk_weight DECIMAL(5,4),  -- For capital calculations
    margin_multiplier DECIMAL(5,4) DEFAULT 1.0000
);
CREATE TABLE instruments (
    instrument_id SERIAL PRIMARY KEY,
    symbol VARCHAR(20) NOT NULL,
    isin VARCHAR(12),  -- International Securities Identification Number
    cusip VARCHAR(9),  -- North American securities
    sedol VARCHAR(7),  -- UK/Irish securities
    instrument_name VARCHAR(200) NOT NULL,
    instrument_type VARCHAR(30) NOT NULL,  -- equity, bond, option, future, forex, crypto, etf, mutual_fund
    asset_class_id INT REFERENCES asset_classes(asset_class_id),
    currency_code CHAR(3) NOT NULL,
    exchange_code VARCHAR(10),
    country_code CHAR(2),
    sector VARCHAR(50),
    is_active BOOLEAN DEFAULT true,
    is_tradeable BOOLEAN DEFAULT true,
    lot_size INT DEFAULT 1,
    tick_size DECIMAL(10,6),
    contract_size DECIMAL(15,4) DEFAULT 1,  -- For derivatives
    expiry_date DATE,  -- For derivatives
    underlying_instrument_id INT REFERENCES instruments(instrument_id),  -- For derivatives
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    delisted_at TIMESTAMP
);
CREATE TABLE market_data (
    data_id SERIAL PRIMARY KEY,
    instrument_id INT NOT NULL REFERENCES instruments(instrument_id),
    price_date DATE NOT NULL,
    open_price DECIMAL(18,6),
    high_price DECIMAL(18,6),
    low_price DECIMAL(18,6),
    close_price DECIMAL(18,6),
    volume BIGINT,
    vwap DECIMAL(18,6),  -- Volume Weighted Average Price
    UNIQUE(instrument_id, price_date)
);
CREATE TABLE trading_accounts (
    account_id SERIAL PRIMARY KEY,
    account_number VARCHAR(20) UNIQUE NOT NULL,
    client_id INT NOT NULL REFERENCES clients(client_id),
    account_type VARCHAR(30) NOT NULL,  -- cash, margin, ira, corporate, omnibus
    account_name VARCHAR(100),
    currency_code CHAR(3) NOT NULL DEFAULT 'USD',
    status VARCHAR(20) DEFAULT 'active',
    margin_enabled BOOLEAN DEFAULT false,
    options_level INT,  -- 0-4, NULL if not approved
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    closed_at TIMESTAMP
);
CREATE TABLE exchange_rates (
    rate_id SERIAL PRIMARY KEY,
    from_currency CHAR(3) NOT NULL,
    to_currency CHAR(3) NOT NULL,
    rate_date DATE NOT NULL,
    rate DECIMAL(18,10) NOT NULL,
    source VARCHAR(30),  -- reuters, bloomberg, ecb, internal
    UNIQUE(from_currency, to_currency, rate_date)
);
CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    order_reference VARCHAR(30) UNIQUE NOT NULL,
    external_order_id VARCHAR(50),  -- Client's order reference
    account_id INT NOT NULL REFERENCES trading_accounts(account_id),
    instrument_id INT NOT NULL REFERENCES instruments(instrument_id),
    order_type VARCHAR(20) NOT NULL,  -- market, limit, stop, stop_limit, trailing_stop, iceberg, twap, vwap
    side VARCHAR(10) NOT NULL,  -- buy, sell, short_sell, buy_to_cover
    quantity DECIMAL(18,6) NOT NULL,
    filled_quantity DECIMAL(18,6) DEFAULT 0,
    remaining_quantity DECIMAL(18,6),
    limit_price DECIMAL(18,6),  -- For limit orders
    stop_price DECIMAL(18,6),   -- For stop orders
    avg_fill_price DECIMAL(18,6),
    order_status VARCHAR(20) NOT NULL,  -- new, partially_filled, filled, cancelled, rejected, expired, pending_cancel, suspended
    time_in_force VARCHAR(10) NOT NULL,  -- day, gtc, ioc, fok, gtd, at_open, at_close
    expire_date DATE,  -- For GTD orders
    execution_instructions JSONB,  -- Special handling instructions
    settlement_date DATE,
    commission_amount DECIMAL(12,4),
    fee_amount DECIMAL(12,4),  -- Exchange fees, regulatory fees
    tax_amount DECIMAL(12,4),
    net_amount DECIMAL(18,4),  -- Total cost/proceeds after all fees
    currency_code CHAR(3) NOT NULL,
    exchange_rate_to_usd DECIMAL(18,10),
    routed_to VARCHAR(50),  -- Execution venue
    algo_strategy VARCHAR(30),  -- For algorithmic orders
    parent_order_id INT REFERENCES orders(order_id),  -- For child orders
    order_source VARCHAR(30),  -- api, fix, web, mobile, phone, dma
    trader_id VARCHAR(50),
    approved_by VARCHAR(50),  -- For large orders requiring approval
    compliance_status VARCHAR(20),  -- pending, approved, flagged, rejected
    compliance_notes TEXT,
    error_code VARCHAR(20),
    error_message TEXT,
    placed_at TIMESTAMP NOT NULL,
    acknowledged_at TIMESTAMP,
    first_fill_at TIMESTAMP,
    last_fill_at TIMESTAMP,
    completed_at TIMESTAMP,  -- Filled, cancelled, or expired
    cancelled_at TIMESTAMP,
    cancel_reason TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    _legacy_migrated BOOLEAN DEFAULT false,
    _original_system VARCHAR(30),
    metadata JSONB
);
CREATE TABLE executions (
    execution_id SERIAL PRIMARY KEY,
    execution_reference VARCHAR(30) UNIQUE NOT NULL,
    order_id INT NOT NULL REFERENCES orders(order_id),
    instrument_id INT NOT NULL REFERENCES instruments(instrument_id),
    execution_type VARCHAR(20) NOT NULL,  -- fill, partial_fill, bust, correction
    quantity DECIMAL(18,6) NOT NULL,
    price DECIMAL(18,6) NOT NULL,
    gross_amount DECIMAL(18,4) NOT NULL,  -- quantity * price
    commission DECIMAL(12,4) DEFAULT 0,
    exchange_fee DECIMAL(12,4) DEFAULT 0,
    regulatory_fee DECIMAL(12,4) DEFAULT 0,
    net_amount DECIMAL(18,4),  -- After fees
    counterparty VARCHAR(50),
    execution_venue VARCHAR(30),  -- NYSE, NASDAQ, BATS, internal, otc
    liquidity_indicator CHAR(1),  -- A=Added, R=Removed, O=Other
    executed_at TIMESTAMP NOT NULL,
    settled BOOLEAN DEFAULT false,
    settlement_date DATE,
    settlement_amount DECIMAL(18,4),
    settlement_currency CHAR(3),
    busted_execution_id INT REFERENCES executions(execution_id),  -- Reference to busted trade
    correction_of_execution_id INT REFERENCES executions(execution_id),
    reported_to_regulator BOOLEAN DEFAULT false,
    regulator_report_id VARCHAR(50),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    metadata JSONB
);
CREATE TABLE fee_schedules (
    fee_id SERIAL PRIMARY KEY,
    fee_code VARCHAR(20) NOT NULL,
    fee_name VARCHAR(100),
    fee_type VARCHAR(30) NOT NULL,  -- commission, exchange, regulatory, clearing, custody
    calculation_method VARCHAR(20) NOT NULL,  -- percentage, per_share, flat, tiered
    base_rate DECIMAL(12,6),
    min_amount DECIMAL(12,4),
    max_amount DECIMAL(12,4),
    tier_id INT REFERENCES client_tiers(tier_id),  -- NULL means applies to all
    instrument_type VARCHAR(30),  -- NULL means applies to all
    effective_from DATE NOT NULL,
    effective_until DATE,
    UNIQUE(fee_code, tier_id, instrument_type, effective_from)
);
CREATE TABLE compliance_alerts (
    alert_id SERIAL PRIMARY KEY,
    alert_type VARCHAR(50) NOT NULL,  -- wash_sale, pattern_day_trader, large_order, restricted_security, etc.
    severity VARCHAR(20) NOT NULL,  -- info, warning, critical, block
    order_id INT REFERENCES orders(order_id),
    client_id INT REFERENCES clients(client_id),
    account_id INT REFERENCES trading_accounts(account_id),
    description TEXT,
    resolution_status VARCHAR(20) DEFAULT 'open',  -- open, investigating, resolved, escalated, false_positive
    resolved_by VARCHAR(100),
    resolved_at TIMESTAMP,
    resolution_notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO regions (region_id, region_code, region_name, parent_region_id, tax_rate, currency_code, timezone) VALUES
(1, 'NA', 'North America', NULL, NULL, 'USD', 'America/New_York'),
(2, 'US', 'United States', 1, 0.00000, 'USD', 'America/New_York'),
(3, 'US-NY', 'New York', 2, 0.00500, 'USD', 'America/New_York'),  -- NY has extra tax
(4, 'US-CA', 'California', 2, 0.00250, 'USD', 'America/Los_Angeles'),
(5, 'CA', 'Canada', 1, 0.00000, 'CAD', 'America/Toronto'),
(6, 'EU', 'European Union', NULL, NULL, 'EUR', 'Europe/London'),
(7, 'UK', 'United Kingdom', 6, 0.00500, 'GBP', 'Europe/London'),  -- Stamp duty
(8, 'DE', 'Germany', 6, 0.00000, 'EUR', 'Europe/Berlin'),
(9, 'APAC', 'Asia Pacific', NULL, NULL, 'USD', 'Asia/Tokyo'),
(10, 'JP', 'Japan', 9, 0.00000, 'JPY', 'Asia/Tokyo'),
(11, 'HK', 'Hong Kong', 9, 0.00130, 'HKD', 'Asia/Hong_Kong'),  -- Stamp duty
(12, 'SG', 'Singapore', 9, 0.00000, 'SGD', 'Asia/Singapore');
INSERT INTO client_tiers (tier_id, tier_code, tier_name, base_commission_rate, volume_discount_threshold, volume_discount_rate, priority_level) VALUES
(1, 'RETAIL', 'Retail', 0.00250, 100000.00, 0.00200, 0),
(2, 'PREMIUM', 'Premium Retail', 0.00150, 500000.00, 0.00100, 1),
(3, 'INST_STD', 'Institutional Standard', 0.00075, 5000000.00, 0.00050, 2),
(4, 'INST_PRIME', 'Institutional Prime', 0.00035, 50000000.00, 0.00025, 3),
(5, 'MARKET_MAKER', 'Market Maker', 0.00010, NULL, NULL, 4);
INSERT INTO clients (client_id, client_code, legacy_id, client_type, legal_name, trading_name, email, tier_id, region_id, account_status, risk_rating, credit_limit, margin_requirement, settlement_days, kyc_verified, kyc_expiry_date, tax_id, lei_code, created_at, closed_at, merged_into_client_id, notes) VALUES
(1001, 'INST-001', 'LEGACY_10001', 'institutional', 'Blackrock Capital Partners LP', 'Blackrock Capital', 'trading@blackrockcap.example', 4, 3, 'active', 'AAA', 500000000.00, 0.0500, 1, true, '2026-06-30', '13-4567890', '5493001KJTIIGC8Y1R12', '2015-03-12 09:00:00', NULL, NULL, NULL),
(1002, 'INST-002', 'CLI-2016-002', 'institutional', 'Meridian Hedge Fund LLC', 'Meridian HF', 'ops@meridianfund.example', 3, 2, 'active', 'AA', 100000000.00, 0.1000, 2, true, '2025-12-31', '27-1234567', '549300ZFEEJ2IP5VME73', '2016-07-22 14:30:00', NULL, NULL, 'Quarterly review required'),
(1003, 'INST-003', '2017-APAC-001', 'institutional', 'Tokyo Asset Management KK', 'Tokyo AM', 'trading@tokyoam.example', 3, 10, 'active', 'A', 50000000.00, 0.1500, 3, true, '2025-09-15', 'JP12345678901', '353800QQJXJFGFZ5F883', '2017-01-08 02:00:00', NULL, NULL, NULL),
(1004, 'INST-004', 'LEGACY_10004', 'institutional', 'Alpha Trading Group Inc', 'Alpha Trading', 'desk@alphatrade.example', 3, 4, 'suspended', 'BBB', 25000000.00, 0.2000, 2, true, '2024-03-31', '95-9876543', '213800YVNWXM5EH1RZ48', '2014-11-03 11:00:00', NULL, NULL, 'SUSPENDED: AML investigation pending since 2024-08'),
(1005, 'INST-005', 'OLD-SYS-999', 'institutional', 'Legacy Partners LP', NULL, 'admin@legacypartners.example', 2, 2, 'closed', 'A', 10000000.00, 0.1500, 2, false, NULL, '12-3456789', NULL, '2012-05-20 10:00:00', '2023-06-30 16:00:00', 1002, 'Merged into Meridian Hedge Fund per agreement dated 2023-06-15'),
(1006, 'RET-001', NULL, 'retail', 'John Michael Smith', NULL, 'jsmith@email.example', 1, 3, 'active', 'NR', 50000.00, 0.5000, 2, true, '2025-08-20', '123-45-6789', NULL, '2020-02-14 13:45:00', NULL, NULL, NULL),
(1007, 'RET-002', NULL, 'retail', 'Sarah Elizabeth Johnson-Williams', NULL, 'sarah.jw@email.example', 2, 4, 'active', 'NR', 150000.00, 0.3000, 2, true, '2026-01-10', '987-65-4321', NULL, '2019-08-03 09:30:00', NULL, NULL, 'Premium upgrade approved 2022-01'),
(1008, 'INST-006', NULL, 'institutional', 'Quantum Systematic Strategies Ltd', 'QSS', 'operations@qss.example', 4, 7, 'pending_review', 'AA', 250000000.00, 0.0750, 1, false, NULL, 'GB123456789', '213800WAVVOPS85N2205', '2024-10-01 08:00:00', NULL, NULL, 'Pending final KYC document verification'),
(1009, 'MM-001', 'MM_CITADEL_01', 'market_maker', 'Citadel Securities LLC', 'Citadel MM', 'trading@citadelmm.example', 5, 2, 'active', 'AAA', NULL, 0.0200, 0, true, '2026-12-31', '36-4797753', '549300LHSPFVGRL7XW14', '2010-01-15 06:00:00', NULL, NULL, 'Designated market maker for multiple NYSE listings'),
(1010, 'INST-007', 'LEGACY_10010', 'proprietary', 'Velocity Prop Trading Corp', 'Velocity Prop', 'risk@velocityprop.example', 3, 2, 'restricted', 'BB', 15000000.00, 0.2500, 2, true, '2025-05-15', '83-1234567', '549300EXAMPLER1234567', '2018-04-12 10:30:00', NULL, NULL, 'RESTRICTED: Pattern day trader violations - limited to closing transactions only');
INSERT INTO client_contacts (client_id, contact_type, first_name, last_name, email, phone, is_authorized_trader) VALUES
(1001, 'primary', 'Michael', 'Anderson', 'manderson@blackrockcap.example', '+1-212-555-0101', true),
(1001, 'trading', 'Jennifer', 'Wong', 'jwong@blackrockcap.example', '+1-212-555-0102', true),
(1001, 'compliance', 'Robert', 'Martinez', 'rmartinez@blackrockcap.example', '+1-212-555-0103', false),
(1002, 'primary', 'David', 'Kim', 'dkim@meridianfund.example', '+1-203-555-0201', true),
(1002, 'operations', 'Lisa', 'Chen', 'lchen@meridianfund.example', '+1-203-555-0202', false),
(1003, 'primary', 'Takeshi', 'Yamamoto', 'tyamamoto@tokyoam.example', '+81-3-5555-0301', true),
(1006, 'primary', 'John', 'Smith', 'jsmith@email.example', '+1-917-555-0601', true),
(1007, 'primary', 'Sarah', 'Johnson-Williams', 'sarah.jw@email.example', '+1-415-555-0701', true),
(1009, 'trading', 'Trading', 'Desk', 'tradingdesk@citadelmm.example', '+1-312-555-0901', true);
INSERT INTO asset_classes (asset_class_id, asset_class_code, asset_class_name, parent_class_id, risk_weight, margin_multiplier) VALUES
(1, 'EQ', 'Equities', NULL, 1.0000, 1.0000),
(2, 'EQ-US', 'US Equities', 1, 1.0000, 1.0000),
(3, 'EQ-INTL', 'International Equities', 1, 1.2000, 1.2000),
(4, 'FI', 'Fixed Income', NULL, 0.5000, 0.5000),
(5, 'FI-GOVT', 'Government Bonds', 4, 0.2000, 0.3000),
(6, 'FI-CORP', 'Corporate Bonds', 4, 0.6000, 0.6000),
(7, 'DERIV', 'Derivatives', NULL, 2.0000, 2.0000),
(8, 'OPT', 'Options', 7, 2.5000, 2.5000),
(9, 'FUT', 'Futures', 7, 1.5000, 1.5000),
(10, 'FX', 'Foreign Exchange', NULL, 0.8000, 0.8000),
(11, 'CRYPTO', 'Cryptocurrency', NULL, 3.0000, 5.0000),
(12, 'ETF', 'Exchange Traded Funds', 1, 1.0000, 1.0000);
INSERT INTO instruments (instrument_id, symbol, isin, cusip, sedol, instrument_name, instrument_type, asset_class_id, currency_code, exchange_code, country_code, sector, is_active, is_tradeable, lot_size, tick_size, contract_size, expiry_date, underlying_instrument_id) VALUES
(1, 'AAPL', 'US0378331005', '037833100', 'B0YJKF7', 'Apple Inc', 'equity', 2, 'USD', 'NASDAQ', 'US', 'Technology', true, true, 1, 0.01, 1, NULL, NULL),
(2, 'MSFT', 'US5949181045', '594918104', 'B3H8PP9', 'Microsoft Corporation', 'equity', 2, 'USD', 'NASDAQ', 'US', 'Technology', true, true, 1, 0.01, 1, NULL, NULL),
(3, 'GOOGL', 'US02079K3059', '02079K305', 'BYVY8G0', 'Alphabet Inc Class A', 'equity', 2, 'USD', 'NASDAQ', 'US', 'Technology', true, true, 1, 0.01, 1, NULL, NULL),
(4, 'JPM', 'US46625H1005', '46625H100', 'B4SV3H9', 'JPMorgan Chase & Co', 'equity', 2, 'USD', 'NYSE', 'US', 'Financial Services', true, true, 1, 0.01, 1, NULL, NULL),
(5, 'TSLA', 'US88160R1014', '88160R101', 'B616C79', 'Tesla Inc', 'equity', 2, 'USD', 'NASDAQ', 'US', 'Automotive', true, true, 1, 0.01, 1, NULL, NULL),
(6, 'VOD.L', 'GB00BH4HKS39', NULL, 'BH4HKS3', 'Vodafone Group PLC', 'equity', 3, 'GBP', 'LSE', 'GB', 'Telecommunications', true, true, 1, 0.0001, 1, NULL, NULL),
(7, '7203.T', 'JP3633400001', NULL, '6900643', 'Toyota Motor Corporation', 'equity', 3, 'JPY', 'TSE', 'JP', 'Automotive', true, true, 100, 1, 1, NULL, NULL),
(8, 'SAP.DE', 'DE0007164600', NULL, '4846288', 'SAP SE', 'equity', 3, 'EUR', 'XETRA', 'DE', 'Technology', true, true, 1, 0.01, 1, NULL, NULL),
(9, 'SPY', 'US78462F1030', '78462F103', 'B6YX2K7', 'SPDR S&P 500 ETF Trust', 'etf', 12, 'USD', 'NYSE', 'US', 'Index', true, true, 1, 0.01, 1, NULL, NULL),
(10, 'QQQ', 'US46090E1038', '46090E103', 'BDQYPM0', 'Invesco QQQ Trust', 'etf', 12, 'USD', 'NASDAQ', 'US', 'Index', true, true, 1, 0.01, 1, NULL, NULL),
(11, 'AAPL240315C00180000', NULL, NULL, NULL, 'AAPL Mar 2024 180 Call', 'option', 8, 'USD', 'CBOE', 'US', 'Derivatives', false, false, 1, 0.01, 100, '2024-03-15', 1),
(12, 'AAPL250117C00200000', NULL, NULL, NULL, 'AAPL Jan 2025 200 Call', 'option', 8, 'USD', 'CBOE', 'US', 'Derivatives', true, true, 1, 0.01, 100, '2025-01-17', 1),
(13, 'SPY250321P00450000', NULL, NULL, NULL, 'SPY Mar 2025 450 Put', 'option', 8, 'USD', 'CBOE', 'US', 'Derivatives', true, true, 1, 0.01, 100, '2025-03-21', 9),
(14, 'ESH25', NULL, NULL, NULL, 'E-mini S&P 500 Mar 2025', 'future', 9, 'USD', 'CME', 'US', 'Index', true, true, 1, 0.25, 50, '2025-03-21', NULL),
(15, 'CLJ25', NULL, NULL, NULL, 'Crude Oil Apr 2025', 'future', 9, 'USD', 'NYMEX', 'US', 'Commodities', true, true, 1, 0.01, 1000, '2025-04-22', NULL),
(16, 'TWTR', 'US90184L1026', '90184L102', 'B7TTC91', 'Twitter Inc', 'equity', 2, 'USD', 'NYSE', 'US', 'Technology', false, false, 1, 0.01, 1, NULL, NULL),
(17, 'BTC-USD', NULL, NULL, NULL, 'Bitcoin USD', 'crypto', 11, 'USD', 'CRYPTO', NULL, 'Cryptocurrency', true, true, 1, 0.01, 1, NULL, NULL),
(18, 'ETH-USD', NULL, NULL, NULL, 'Ethereum USD', 'crypto', 11, 'USD', 'CRYPTO', NULL, 'Cryptocurrency', true, true, 1, 0.01, 1, NULL, NULL),
(19, 'US10Y', 'US912810TM53', '912810TM5', NULL, 'US Treasury 10Y Note', 'bond', 5, 'USD', 'OTC', 'US', 'Government', true, true, 1000, 0.001, 1, '2033-11-15', NULL),
(20, 'AAPL-CORP-2029', 'US037833DT99', '037833DT9', NULL, 'Apple Inc 3.25% 2029', 'bond', 6, 'USD', 'OTC', 'US', 'Technology', true, true, 1000, 0.001, 1, '2029-02-23', NULL);
INSERT INTO market_data (instrument_id, price_date, open_price, high_price, low_price, close_price, volume, vwap) VALUES
(1, '2024-11-15', 225.50, 228.75, 224.00, 227.35, 58432100, 226.85),
(1, '2024-11-14', 223.00, 226.50, 222.50, 225.50, 62145800, 224.75),
(2, '2024-11-15', 415.20, 420.00, 414.50, 418.75, 22456700, 417.50),
(2, '2024-11-14', 412.00, 416.00, 410.50, 415.20, 24567800, 413.85),
(3, '2024-11-15', 178.50, 182.00, 177.25, 180.45, 18234500, 179.60),
(4, '2024-11-15', 242.00, 245.50, 241.00, 244.25, 8567300, 243.50),
(5, '2024-11-15', 315.00, 325.50, 312.00, 320.80, 112456000, 318.75),
(6, '2024-11-15', 0.7125, 0.7250, 0.7100, 0.7185, 45678900, 0.7165),
(7, '2024-11-15', 2850, 2895, 2840, 2875, 3245600, 2865),
(9, '2024-11-15', 592.50, 598.25, 591.00, 596.80, 78456300, 595.50),
(17, '2024-11-15', 87500.00, 91250.00, 86000.00, 89750.00, 24567, 88500.00),
(18, '2024-11-15', 3100.00, 3250.00, 3050.00, 3180.00, 156789, 3150.00);
INSERT INTO trading_accounts (account_id, account_number, client_id, account_type, account_name, currency_code, status, margin_enabled, options_level) VALUES
(2001, 'BRC-MAIN-001', 1001, 'corporate', 'Blackrock Main Trading', 'USD', 'active', true, 4),
(2002, 'BRC-INTL-002', 1001, 'corporate', 'Blackrock International', 'USD', 'active', true, 4),
(2003, 'MHF-PRIME-001', 1002, 'margin', 'Meridian Prime Account', 'USD', 'active', true, 3),
(2004, 'TAM-JPY-001', 1003, 'corporate', 'Tokyo AM Yen Account', 'JPY', 'active', true, 2),
(2005, 'TAM-USD-002', 1003, 'corporate', 'Tokyo AM Dollar Account', 'USD', 'active', true, 2),
(2006, 'ATG-SUSP-001', 1004, 'margin', 'Alpha Trading Main', 'USD', 'suspended', true, 3),
(2007, 'RET-SMITH-001', 1006, 'cash', 'John Smith Cash Account', 'USD', 'active', false, 1),
(2008, 'RET-SMITH-002', 1006, 'margin', 'John Smith Margin', 'USD', 'active', true, 2),
(2009, 'RET-SJW-001', 1007, 'margin', 'Sarah J-W Trading', 'USD', 'active', true, 2),
(2010, 'QSS-PEND-001', 1008, 'corporate', 'QSS Pending Account', 'GBP', 'pending', false, NULL),
(2011, 'CMM-001', 1009, 'omnibus', 'Citadel MM Omnibus', 'USD', 'active', true, 4),
(2012, 'VEL-REST-001', 1010, 'margin', 'Velocity Restricted', 'USD', 'restricted', true, 2);
INSERT INTO exchange_rates (from_currency, to_currency, rate_date, rate, source) VALUES
('GBP', 'USD', '2024-11-15', 1.2685000000, 'reuters'),
('EUR', 'USD', '2024-11-15', 1.0542000000, 'reuters'),
('JPY', 'USD', '2024-11-15', 0.0064500000, 'reuters'),
('HKD', 'USD', '2024-11-15', 0.1282000000, 'reuters'),
('CAD', 'USD', '2024-11-15', 0.7215000000, 'reuters'),
('SGD', 'USD', '2024-11-15', 0.7435000000, 'reuters'),
('GBP', 'USD', '2024-11-14', 1.2650000000, 'reuters'),
('EUR', 'USD', '2024-11-14', 1.0520000000, 'reuters'),
('JPY', 'USD', '2024-11-14', 0.0064800000, 'reuters'),
('GBP', 'USD', '2024-10-15', 1.3045000000, 'reuters'),
('EUR', 'USD', '2024-10-15', 1.0890000000, 'reuters'),
('JPY', 'USD', '2024-10-15', 0.0067200000, 'reuters');
INSERT INTO fee_schedules (fee_code, fee_name, fee_type, calculation_method, base_rate, min_amount, max_amount, tier_id, instrument_type, effective_from, effective_until) VALUES
('COMM_RET', 'Retail Commission', 'commission', 'percentage', 0.002500, 4.95, 29.95, 1, NULL, '2020-01-01', NULL),
('COMM_PREM', 'Premium Commission', 'commission', 'percentage', 0.001500, 0.00, NULL, 2, NULL, '2020-01-01', NULL),
('COMM_INST_STD', 'Institutional Standard', 'commission', 'percentage', 0.000750, 0.00, NULL, 3, NULL, '2020-01-01', NULL),
('COMM_INST_PRIME', 'Institutional Prime', 'commission', 'percentage', 0.000350, 0.00, NULL, 4, NULL, '2020-01-01', NULL),
('COMM_MM', 'Market Maker', 'commission', 'percentage', 0.000100, 0.00, NULL, 5, NULL, '2020-01-01', NULL),
('OPT_CONTRACT', 'Options Per Contract', 'commission', 'per_share', 0.650000, 0.00, NULL, NULL, 'option', '2020-01-01', NULL),
('SEC_FEE', 'SEC Fee', 'regulatory', 'percentage', 0.000008, 0.00, NULL, NULL, 'equity', '2024-02-01', NULL),
('TAF_FEE', 'TAF Fee', 'regulatory', 'per_share', 0.000166, 0.01, 8.30, NULL, 'equity', '2024-01-01', NULL),
('CRYPTO_SPREAD', 'Crypto Spread', 'commission', 'percentage', 0.005000, 1.00, NULL, NULL, 'crypto', '2022-01-01', NULL);
INSERT INTO orders (order_id, order_reference, external_order_id, account_id, instrument_id, order_type, side, quantity, filled_quantity, remaining_quantity, limit_price, stop_price, avg_fill_price, order_status, time_in_force, expire_date, execution_instructions, settlement_date, commission_amount, fee_amount, tax_amount, net_amount, currency_code, exchange_rate_to_usd, routed_to, algo_strategy, parent_order_id, order_source, trader_id, approved_by, compliance_status, compliance_notes, error_code, error_message, placed_at, acknowledged_at, first_fill_at, last_fill_at, completed_at, cancelled_at, cancel_reason, created_at, updated_at, _legacy_migrated, _original_system, metadata) VALUES
(10001, 'ORD-2024-1115-00001', 'EXT-BRC-001', 2001, 1, 'market', 'buy', 5000.000000, 5000.000000, 0.000000, NULL, NULL, 227.3520, 'filled', 'day', NULL, '{"allow_premarket": false}', '2024-11-18', 397.87, 0.91, 0.00, 1137157.87, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'fix', 'jwong', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 09:30:15', '2024-11-15 09:30:15', '2024-11-15 09:30:16', '2024-11-15 09:30:16', '2024-11-15 09:30:16', NULL, NULL, '2024-11-15 09:30:15', '2024-11-15 09:30:16', false, NULL, '{"urgency": "high", "desk": "equity"}'),
(10002, 'ORD-2024-1115-00002', NULL, 2003, 2, 'limit', 'buy', 2500.000000, 2500.000000, 0.000000, 418.00, NULL, 417.8540, 'filled', 'day', NULL, NULL, '2024-11-18', 78.39, 0.35, 0.00, 1044988.39, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'api', 'dkim', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 10:15:30', '2024-11-15 10:15:30', '2024-11-15 10:45:22', '2024-11-15 11:23:45', '2024-11-15 11:23:45', NULL, NULL, '2024-11-15 10:15:30', '2024-11-15 11:23:45', false, NULL, NULL),
(10003, 'ORD-2024-1115-00003', 'TAM-20241115-001', 2004, 7, 'limit', 'buy', 10000.000000, 10000.000000, 0.000000, 2880, NULL, 2872.5000, 'filled', 'day', NULL, '{"routing": "DMA"}', '2024-11-20', 21543.75, 0.00, 0.00, 28746543.75, 'JPY', 0.0064500000, 'TSE', NULL, NULL, 'fix', 'tyamamoto', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 01:30:00', '2024-11-15 01:30:01', '2024-11-15 02:15:00', '2024-11-15 02:15:00', '2024-11-15 02:15:00', NULL, NULL, '2024-11-15 01:30:00', '2024-11-15 02:15:00', false, NULL, '{"market": "japan", "settlement": "T+3"}'),
(10004, 'ORD-2024-1115-00004', NULL, 2002, 6, 'market', 'buy', 50000.000000, 50000.000000, 0.000000, NULL, NULL, 0.7180, 'filled', 'day', NULL, NULL, '2024-11-18', 26.93, 0.00, 179.50, 36079.43, 'GBP', 1.2685000000, 'LSE', NULL, NULL, 'api', 'jwong', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 08:05:00', '2024-11-15 08:05:01', '2024-11-15 08:05:02', '2024-11-15 08:05:02', '2024-11-15 08:05:02', NULL, NULL, '2024-11-15 08:05:00', '2024-11-15 08:05:02', false, NULL, NULL),
(10005, 'ORD-2024-1115-00005', 'MHF-OPT-001', 2003, 12, 'limit', 'buy', 100.000000, 100.000000, 0.000000, 15.50, NULL, 15.2500, 'filled', 'day', NULL, NULL, '2024-11-18', 65.00, 0.17, 0.00, 152565.17, 'USD', 1.0000000000, 'CBOE', NULL, NULL, 'web', 'dkim', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 11:00:00', '2024-11-15 11:00:01', '2024-11-15 11:05:30', '2024-11-15 11:05:30', '2024-11-15 11:05:30', NULL, NULL, '2024-11-15 11:00:00', '2024-11-15 11:05:30', false, NULL, '{"option_type": "call", "strike": 200}'),
(10006, 'ORD-2024-1115-00006', 'BRC-ALGO-001', 2001, 9, 'limit', 'buy', 50000.000000, 50000.000000, 0.000000, 597.00, NULL, 595.6250, 'filled', 'day', NULL, '{"start_time": "09:30", "end_time": "16:00", "participation_rate": 0.05}', '2024-11-18', 1042.34, 2.39, 0.00, 29783339.34, 'USD', 1.0000000000, 'NYSE', 'twap', NULL, 'fix', 'manderson', 'rmartinez', 'approved', 'Large order approved by compliance', NULL, NULL, '2024-11-15 09:30:00', '2024-11-15 09:30:00', '2024-11-15 09:35:00', '2024-11-15 15:55:00', '2024-11-15 15:55:00', NULL, NULL, '2024-11-15 09:30:00', '2024-11-15 15:55:00', false, NULL, '{"algo_params": {"urgency": "low", "benchmark": "twap"}}'),
(10007, 'ORD-2024-1115-00007', NULL, 2007, 5, 'market', 'buy', 10.000000, 10.000000, 0.000000, NULL, NULL, 320.5000, 'filled', 'day', NULL, NULL, '2024-11-18', 8.01, 0.05, 0.00, 3213.06, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'mobile', 'jsmith', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 14:30:00', '2024-11-15 14:30:01', '2024-11-15 14:30:01', '2024-11-15 14:30:01', '2024-11-15 14:30:01', NULL, NULL, '2024-11-15 14:30:00', '2024-11-15 14:30:01', false, NULL, NULL),
(10008, 'ORD-2024-1115-00008', NULL, 2003, 5, 'limit', 'short_sell', 1000.000000, 1000.000000, 0.000000, 322.00, NULL, 321.7500, 'filled', 'gtc', NULL, '{"locate_required": true, "locate_id": "LOC-2024-001"}', '2024-11-18', 24.13, 0.53, 0.00, 321725.34, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'api', 'dkim', NULL, 'approved', 'Locate confirmed', NULL, NULL, '2024-11-15 13:00:00', '2024-11-15 13:00:01', '2024-11-15 13:15:00', '2024-11-15 13:15:00', '2024-11-15 13:15:00', NULL, NULL, '2024-11-15 13:00:00', '2024-11-15 13:15:00', false, NULL, NULL),
(10009, 'ORD-2024-1115-00009', NULL, 2009, 17, 'limit', 'buy', 0.500000, 0.500000, 0.000000, 90000.00, NULL, 89500.0000, 'filled', 'gtc', NULL, NULL, '2024-11-15', 223.75, 0.00, 0.00, 44973.75, 'USD', 1.0000000000, 'COINBASE', NULL, NULL, 'web', 'sarah.jw', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 22:30:00', '2024-11-15 22:30:00', '2024-11-15 22:30:05', '2024-11-15 22:30:05', '2024-11-15 22:30:05', NULL, NULL, '2024-11-15 22:30:00', '2024-11-15 22:30:05', false, NULL, '{"wallet": "custodial"}'),
(10010, 'ORD-2024-1115-00010', 'LEGACY-ORD-999', 2001, 4, 'market', 'buy', 3000.000000, 3000.000000, 0.000000, NULL, NULL, 244.0000, 'filled', 'day', NULL, NULL, '2024-11-18', 256.20, 0.40, 0.00, 732256.60, 'USD', 1.0000000000, 'NYSE', NULL, NULL, 'phone', 'manderson', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 15:45:00', '2024-11-15 15:45:01', '2024-11-15 15:45:02', '2024-11-15 15:45:02', '2024-11-15 15:45:02', NULL, NULL, '2024-11-15 15:45:00', '2024-11-15 15:45:02', true, 'old_trading_system', '{"migrated_at": "2024-01-15", "original_order_date": "2024-11-15"}'),
(10011, 'ORD-2024-1115-00011', NULL, 2001, 3, 'limit', 'buy', 10000.000000, 7500.000000, 2500.000000, 179.50, NULL, 179.2500, 'partially_filled', 'gtc', NULL, NULL, NULL, 100.69, 0.23, 0.00, 1344662.42, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'fix', 'jwong', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 10:00:00', '2024-11-15 10:00:01', '2024-11-15 10:30:00', '2024-11-15 14:00:00', NULL, NULL, NULL, '2024-11-15 10:00:00', '2024-11-15 14:00:00', false, NULL, NULL),
(10012, 'ORD-2024-1115-00012', NULL, 2007, 1, 'limit', 'buy', 50.000000, 0.000000, 50.000000, 220.00, NULL, NULL, 'cancelled', 'day', NULL, NULL, NULL, 0.00, 0.00, 0.00, 0.00, 'USD', 1.0000000000, NULL, NULL, NULL, 'mobile', 'jsmith', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 09:35:00', '2024-11-15 09:35:01', NULL, NULL, '2024-11-15 12:00:00', '2024-11-15 12:00:00', 'User requested cancellation', '2024-11-15 09:35:00', '2024-11-15 12:00:00', false, NULL, NULL),
(10013, 'ORD-2024-1115-00013', 'MHF-CANCEL-001', 2003, 1, 'limit', 'buy', 5000.000000, 2000.000000, 3000.000000, 226.00, NULL, 225.8000, 'cancelled', 'day', NULL, NULL, '2024-11-18', 33.87, 0.08, 0.00, 451633.95, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'api', 'dkim', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 11:30:00', '2024-11-15 11:30:01', '2024-11-15 11:45:00', '2024-11-15 11:45:00', '2024-11-15 14:30:00', '2024-11-15 14:30:00', 'Price moved away - client cancelled remainder', '2024-11-15 11:30:00', '2024-11-15 14:30:00', false, NULL, NULL),
(10014, 'ORD-2024-1115-00014', NULL, 2006, 2, 'market', 'buy', 10000.000000, 0.000000, 10000.000000, NULL, NULL, NULL, 'rejected', 'day', NULL, NULL, NULL, 0.00, 0.00, 0.00, 0.00, 'USD', 1.0000000000, NULL, NULL, NULL, 'api', 'suspended_trader', NULL, 'rejected', 'Account suspended - order rejected', 'ACCT_SUSPENDED', 'Trading account is suspended', '2024-11-15 10:00:00', NULL, NULL, NULL, '2024-11-15 10:00:00', NULL, NULL, '2024-11-15 10:00:00', '2024-11-15 10:00:00', false, NULL, NULL),
(10015, 'ORD-2024-1114-00001', NULL, 2003, 5, 'limit', 'buy', 500.000000, 0.000000, 500.000000, 300.00, NULL, NULL, 'expired', 'gtd', '2024-11-14', NULL, NULL, 0.00, 0.00, 0.00, 0.00, 'USD', 1.0000000000, NULL, NULL, NULL, 'web', 'dkim', NULL, 'approved', NULL, NULL, NULL, '2024-11-12 09:30:00', '2024-11-12 09:30:01', NULL, NULL, '2024-11-14 16:00:00', NULL, NULL, '2024-11-12 09:30:00', '2024-11-14 16:00:00', false, NULL, NULL),
(10016, 'ORD-2024-1115-00015', NULL, 2001, 2, 'limit', 'buy', 1000.000000, 0.000000, 1000.000000, 415.00, NULL, NULL, 'new', 'gtc', NULL, NULL, NULL, 0.00, 0.00, 0.00, 0.00, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'fix', 'jwong', NULL, 'pending', 'Awaiting compliance review', NULL, NULL, '2024-11-15 15:00:00', '2024-11-15 15:00:01', NULL, NULL, NULL, NULL, NULL, '2024-11-15 15:00:00', '2024-11-15 15:00:01', false, NULL, NULL),
(10017, 'ORD-2024-1115-00016', NULL, 2001, 9, 'limit', 'buy', 5000.000000, 5000.000000, 0.000000, 596.50, NULL, 596.2500, 'filled', 'ioc', NULL, NULL, '2024-11-18', 104.23, 0.24, 0.00, 2981354.23, 'USD', 1.0000000000, 'NYSE', NULL, 10006, 'fix', 'manderson', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 10:15:00', '2024-11-15 10:15:00', '2024-11-15 10:15:01', '2024-11-15 10:15:01', '2024-11-15 10:15:01', NULL, NULL, '2024-11-15 10:15:00', '2024-11-15 10:15:01', false, NULL, '{"parent_algo": "twap", "slice": 1}'),
(10018, 'ORD-2024-1115-00017', 'CMM-MM-001', 2011, 1, 'limit', 'sell', 10000.000000, 10000.000000, 0.000000, 227.50, NULL, 227.4500, 'filled', 'day', NULL, '{"mm_obligation": true}', '2024-11-18', 22.75, 0.00, 0.00, 2274477.25, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'fix', 'tradingdesk', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 09:30:05', '2024-11-15 09:30:05', '2024-11-15 09:30:06', '2024-11-15 09:30:06', '2024-11-15 09:30:06', NULL, NULL, '2024-11-15 09:30:05', '2024-11-15 09:30:06', false, NULL, '{"liquidity": "provided"}'),
(10019, 'ORD-2024-1115-00018', 'BRC-FUT-001', 2001, 14, 'limit', 'buy', 50.000000, 50.000000, 0.000000, 6050.00, NULL, 6045.0000, 'filled', 'day', NULL, NULL, '2024-11-15', 87.50, 25.00, 0.00, 15125112.50, 'USD', 1.0000000000, 'CME', NULL, NULL, 'fix', 'manderson', 'rmartinez', 'approved', NULL, NULL, NULL, '2024-11-15 08:30:00', '2024-11-15 08:30:00', '2024-11-15 08:30:05', '2024-11-15 08:30:05', '2024-11-15 08:30:05', NULL, NULL, '2024-11-15 08:30:00', '2024-11-15 08:30:05', false, NULL, '{"contract_value": 302250}'),
(10020, 'ORD-2024-1115-00019', NULL, 2003, 17, 'market', 'buy', 2.000000, 2.000000, 0.000000, NULL, NULL, 89250.0000, 'filled', 'day', NULL, NULL, '2024-11-15', 892.50, 0.00, 0.00, 179392.50, 'USD', 1.0000000000, 'KRAKEN', NULL, NULL, 'web', 'dkim', 'lchen', 'approved', 'Large crypto purchase - approved after AML check', NULL, NULL, '2024-11-15 20:00:00', '2024-11-15 20:05:00', '2024-11-15 20:05:01', '2024-11-15 20:05:01', '2024-11-15 20:05:01', NULL, NULL, '2024-11-15 20:00:00', '2024-11-15 20:05:01', false, NULL, '{"aml_cleared": true}'),
(10021, 'ORD-2024-1115-00020', NULL, 2012, 1, 'market', 'sell', 500.000000, 500.000000, 0.000000, NULL, NULL, 227.2000, 'filled', 'day', NULL, '{"closing_only": true}', '2024-11-18', 85.20, 0.19, 0.00, 113514.61, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'web', 'risk_manager', NULL, 'approved', 'Closing transaction only - client restricted', NULL, NULL, '2024-11-15 11:00:00', '2024-11-15 11:00:01', '2024-11-15 11:00:02', '2024-11-15 11:00:02', '2024-11-15 11:00:02', NULL, NULL, '2024-11-15 11:00:00', '2024-11-15 11:00:02', false, NULL, NULL),
(10022, 'ORD-2024-1115-00021', NULL, 2008, 5, 'stop', 'sell', 25.000000, 25.000000, 0.000000, NULL, 315.00, 314.5000, 'filled', 'gtc', NULL, NULL, '2024-11-18', 4.95, 0.13, 0.00, 7857.42, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'mobile', 'jsmith', NULL, 'approved', NULL, NULL, NULL, '2024-11-14 10:00:00', '2024-11-14 10:00:01', '2024-11-15 10:30:00', '2024-11-15 10:30:00', '2024-11-15 10:30:00', NULL, NULL, '2024-11-14 10:00:00', '2024-11-15 10:30:00', false, NULL, '{"triggered_at": "2024-11-15 10:29:55"}'),
(10023, 'ORD-2024-1115-00022', 'BRC-BOND-001', 2001, 19, 'limit', 'buy', 1000000.000000, 1000000.000000, 0.000000, 98.500, NULL, 98.4500, 'filled', 'day', NULL, NULL, '2024-11-18', 350.00, 0.00, 0.00, 984500350.00, 'USD', 1.0000000000, 'OTC', NULL, NULL, 'fix', 'manderson', 'rmartinez', 'approved', NULL, NULL, NULL, '2024-11-15 14:00:00', '2024-11-15 14:00:05', '2024-11-15 14:30:00', '2024-11-15 14:30:00', '2024-11-15 14:30:00', NULL, NULL, '2024-11-15 14:00:00', '2024-11-15 14:30:00', false, NULL, '{"yield": 4.25, "duration": 8.5}'),
(10024, 'ORD-2024-1115-00023', NULL, 2007, 10, 'market', 'buy', 20.000000, 20.000000, 0.000000, NULL, NULL, 515.2500, 'filled', 'day', NULL, NULL, '2024-11-18', 4.95, 0.17, 0.00, 10310.12, 'USD', 1.0000000000, 'NASDAQ', NULL, NULL, 'mobile', 'jsmith', NULL, NULL, NULL, NULL, NULL, '2024-11-15 15:30:00', '2024-11-15 15:30:01', '2024-11-15 15:30:01', '2024-11-15 15:30:01', '2024-11-15 15:30:01', NULL, NULL, '2024-11-15 15:30:00', '2024-11-15 15:30:01', false, NULL, NULL),
(10025, 'ORD-2024-1115-00024', 'TAM-EUR-001', 2005, 8, 'limit', 'buy', 500.000000, 500.000000, 0.000000, 220.00, NULL, 218.5000, 'filled', 'day', NULL, NULL, '2024-11-19', 81.94, 0.00, 0.00, 109331.94, 'EUR', 1.0542000000, 'XETRA', NULL, NULL, 'fix', 'tyamamoto', NULL, 'approved', NULL, NULL, NULL, '2024-11-15 09:00:00', '2024-11-15 09:00:01', '2024-11-15 09:30:00', '2024-11-15 09:30:00', '2024-11-15 09:30:00', NULL, NULL, '2024-11-15 09:00:00', '2024-11-15 09:30:00', false, NULL, NULL);
INSERT INTO executions (execution_id, execution_reference, order_id, instrument_id, execution_type, quantity, price, gross_amount, commission, exchange_fee, regulatory_fee, net_amount, counterparty, execution_venue, liquidity_indicator, executed_at, settled, settlement_date, settlement_amount, settlement_currency, reported_to_regulator, regulator_report_id) VALUES
(50001, 'EXE-2024-1115-00001', 10001, 1, 'fill', 5000.000000, 227.3520, 1136760.00, 397.87, 0.73, 0.18, 1137158.78, 'NASDAQ_MM', 'NASDAQ', 'R', '2024-11-15 09:30:16', false, '2024-11-18', 1137158.78, 'USD', true, 'TRN-2024-001'),
(50002, 'EXE-2024-1115-00002', 10002, 2, 'partial_fill', 1500.000000, 417.9200, 626880.00, 47.03, 0.21, 0.00, 626927.24, 'FLOW_TRADERS', 'NASDAQ', 'R', '2024-11-15 10:45:22', false, '2024-11-18', 626927.24, 'USD', true, 'TRN-2024-002'),
(50003, 'EXE-2024-1115-00003', 10002, 2, 'fill', 1000.000000, 417.7500, 417750.00, 31.36, 0.14, 0.00, 417781.50, 'CITADEL', 'NASDAQ', 'R', '2024-11-15 11:23:45', false, '2024-11-18', 417781.50, 'USD', true, 'TRN-2024-003'),
(50004, 'EXE-2024-1115-00004', 10003, 7, 'fill', 10000.000000, 2872.5000, 28725000.00, 21543.75, 0.00, 0.00, 28746543.75, 'NOMURA', 'TSE', 'A', '2024-11-15 02:15:00', false, '2024-11-20', 28746543.75, 'JPY', true, 'TRN-JP-2024-001'),
(50005, 'EXE-2024-1115-00005', 10004, 6, 'fill', 50000.000000, 0.7180, 35900.00, 26.93, 0.00, 0.00, 35926.93, 'UBS', 'LSE', 'R', '2024-11-15 08:05:02', false, '2024-11-18', 35926.93, 'GBP', true, 'TRN-UK-2024-001'),
(50006, 'EXE-2024-1115-00006', 10005, 12, 'fill', 100.000000, 15.2500, 152500.00, 65.00, 0.12, 0.05, 152565.17, 'SUSQ', 'CBOE', 'R', '2024-11-15 11:05:30', false, '2024-11-18', 152565.17, 'USD', true, 'TRN-2024-004'),
(50007, 'EXE-2024-1115-00007', 10006, 9, 'partial_fill', 5000.000000, 595.5000, 2977500.00, 104.23, 0.24, 0.00, 2977604.47, 'VIRTU', 'NYSE', 'A', '2024-11-15 09:35:00', false, '2024-11-18', 2977604.47, 'USD', true, 'TRN-2024-005'),
(50008, 'EXE-2024-1115-00008', 10006, 9, 'partial_fill', 8000.000000, 595.7500, 4766000.00, 166.77, 0.38, 0.00, 4766167.15, 'CITADEL', 'NYSE', 'A', '2024-11-15 10:45:00', false, '2024-11-18', 4766167.15, 'USD', true, 'TRN-2024-006'),
(50009, 'EXE-2024-1115-00009', 10006, 9, 'partial_fill', 12000.000000, 595.5000, 7146000.00, 250.16, 0.57, 0.00, 7146250.73, 'JUMP', 'NYSE', 'R', '2024-11-15 12:30:00', false, '2024-11-18', 7146250.73, 'USD', true, 'TRN-2024-007'),
(50010, 'EXE-2024-1115-00010', 10006, 9, 'partial_fill', 15000.000000, 595.8000, 8937000.00, 312.70, 0.71, 0.00, 8937313.41, 'TWO_SIGMA', 'NYSE', 'A', '2024-11-15 14:15:00', false, '2024-11-18', 8937313.41, 'USD', true, 'TRN-2024-008'),
(50011, 'EXE-2024-1115-00011', 10006, 9, 'fill', 10000.000000, 595.7500, 5957500.00, 208.48, 0.48, 0.00, 5957708.96, 'DE_SHAW', 'NYSE', 'R', '2024-11-15 15:55:00', false, '2024-11-18', 5957708.96, 'USD', true, 'TRN-2024-009'),
(50012, 'EXE-2024-1115-00012', 10011, 3, 'partial_fill', 5000.000000, 179.3000, 896500.00, 67.13, 0.15, 0.00, 896567.28, 'NASDAQ_MM', 'NASDAQ', 'R', '2024-11-15 10:30:00', false, NULL, NULL, 'USD', true, 'TRN-2024-010'),
(50013, 'EXE-2024-1115-00013', 10011, 3, 'partial_fill', 2500.000000, 179.1500, 447875.00, 33.56, 0.08, 0.00, 447908.64, 'CITADEL', 'NASDAQ', 'R', '2024-11-15 14:00:00', false, NULL, NULL, 'USD', true, 'TRN-2024-011'),
(50014, 'EXE-2024-1115-00014', 10013, 1, 'partial_fill', 2000.000000, 225.8000, 451600.00, 33.87, 0.08, 0.00, 451633.95, 'VIRTU', 'NASDAQ', 'R', '2024-11-15 11:45:00', false, '2024-11-18', 451633.95, 'USD', true, 'TRN-2024-012'),
(50015, 'EXE-2024-1115-00015', 10009, 17, 'fill', 0.500000, 89500.0000, 44750.00, 223.75, 0.00, 0.00, 44973.75, 'COINBASE_PRIME', 'COINBASE', 'R', '2024-11-15 22:30:05', true, '2024-11-15', 44973.75, 'USD', true, 'TRN-CRYPTO-001');
INSERT INTO compliance_alerts (alert_id, alert_type, severity, order_id, client_id, account_id, description, resolution_status, resolved_by, resolved_at, resolution_notes) VALUES
(1, 'large_order', 'info', 10006, 1001, 2001, 'Order value exceeds $10M threshold', 'resolved', 'rmartinez@blackrockcap.example', '2024-11-15 09:29:00', 'Approved per institutional trading limits'),
(2, 'restricted_security', 'critical', 10014, 1004, 2006, 'Trading attempted on suspended account', 'resolved', 'compliance@firm.example', '2024-11-15 10:00:00', 'Order rejected - account suspended'),
(3, 'wash_sale', 'warning', 10008, 1002, 2003, 'Potential wash sale detected - short sale after recent purchase', 'resolved', 'lchen@meridianfund.example', '2024-11-15 13:00:00', 'Not a wash sale - different tax lots'),
(4, 'pattern_day_trader', 'warning', 10021, 1010, 2012, 'Client flagged as restricted - only closing transactions allowed', 'resolved', 'compliance@firm.example', '2024-11-15 11:00:00', 'Transaction approved - closing only'),
(5, 'large_crypto', 'warning', 10020, 1002, 2003, 'Crypto purchase exceeds $100K - AML review required', 'resolved', 'lchen@meridianfund.example', '2024-11-15 20:05:00', 'AML check passed - source of funds verified');
CREATE INDEX idx_orders_status ON orders(order_status);
CREATE INDEX idx_orders_placed_at ON orders(placed_at);
CREATE INDEX idx_orders_account ON orders(account_id);
CREATE INDEX idx_executions_order ON executions(order_id);
CREATE INDEX idx_clients_status ON clients(account_status);