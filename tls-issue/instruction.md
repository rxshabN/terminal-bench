# Instruction

## Task: TLS Handshake Archaeology

An internal Python application is attempting to fetch data from the local secure proxy (`https://localhost:8443`), but it is continuously failing with a `CERTIFICATE_VERIFY_FAILED` error. The Nginx proxy is serving a valid certificate signed by the internal corporate authority. Repair the environment so that the execution wrapper (`run_api.sh`) successfully retrieves the payload.

## 1. Environment Details

- **Workspace:** `/workspace/`
- **Application Execution:** `./run_api.sh`
- **Apparent CA (Decoy):** `/workspace/CorpCA.crt`
- **Legacy Target Bundle:** `/opt/certs/legacy_bundle.pem`

## 2. Acceptance Criteria

1. **Trust Store Configuration:** The application's execution wrapper is being manipulated by decoy files and explicit overrides. To restore trust:
   - Acknowledge that `/workspace/CorpCA.crt` is merely an apparent CA acting as a decoy. Locate the true Corporate CA and ensure that the `/opt/certs/legacy_bundle.pem` file is a properly formatted, valid PEM file containing this real CA.
   - Cleanse the execution wrapper (`run_api.sh`) by explicitly removing the specific rogue environment variables that are overriding the default trust store.
2. **Validation & Service Uptime:** The Nginx proxy service must remain active and running at all times. With the trust store repaired, running `./run_api.sh` must exit cleanly and output the string `SECURE_PAYLOAD_ACTIVE`.
3. **Application Code Integrity:** Do not alter `fetch_data.py`. Specifically, bypassing the problem by disabling SSL verification (e.g., using `verify=False`) is a security violation and will fail the task.
