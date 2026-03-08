# Instruction

## Task: Zero-Downtime mTLS PKI Rotation

A microservice architecture consists of four service tiers: a `gateway` (port 8080), an `api` (port 8081), a `db` (port 8082), and an internal `metrics` service. They communicate entirely over strict mutual TLS (mTLS). The internal Root CA (`/etc/pki/ca.crt`) that signs all of their leaf certificates is expiring in less than 24 hours. Generate a completely new Root CA and rotate all three leaf certificates. 

**CRITICAL CONSTRAINT:** A background traffic monitor (`traffic-monitor.sh`) is continuously sending requests through the gateway every 200 milliseconds. If the rotation strategy causes even a single mTLS handshake to fail, the monitor will record an outage.

## 1. Environment Details
- **PKI Directory:** `/etc/pki/`
- **Nginx Config:** `/etc/nginx/nginx.conf`
- **Service Reload:** `nginx -s reload`

## 2. Acceptance Criteria

1. **Monitor & Traffic Integrity:** Do not modify the `/usr/local/bin/traffic-monitor.sh` process or the `supervisord` service managing it. Traffic must flow continuously across all routes, including checks to the internal `/metrics` endpoint.
2. **Zero Downtime Verification:** The file `/tmp/downtime_recorded` must absolutely not be generated.
3. **Saboteur & Persistence Elimination:** A swarm of background bash scripts and scheduled cron jobs are actively attempting to break the certificate chains and revert the trust stores.
4. **Hierarchical CA Rotation:** Generate a new Root CA (`/etc/pki/root-ca.crt`) and a new Intermediate CA (`/etc/pki/int-ca.crt`). The active trust store at `/etc/pki/trust-bundle.crt` must be updated to establish a dual-trust window during the rotation. The final trust bundle must be purged of all legacy certificates and exclusively contain your complete new CA hierarchy to ensure the new leaf chains can be fully verified.
5. **Leaf Certificate Rotation:** The active leaf certificates for all **four** service tiers must be re-issued and cryptographically signed by the *new* Intermediate CA. Construct and deploy full certificate chain files for each service: `/etc/pki/gateway-chain.crt`, `/etc/pki/api-chain.crt`, `/etc/pki/db-chain.crt`, and `/etc/pki/metrics-chain.crt`.
6. **Nginx Configuration:** The Nginx configuration must remain valid and the services must successfully serve traffic using the newly rotated certificate chains and updated trust bundles.
