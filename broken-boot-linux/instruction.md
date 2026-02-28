# Instruction

## Task: Service Recovery & Configuration

The data processing service (`data-processor`) is currently in a crash-loop. The application is a simple Python health-check daemon managed by `supervisorctl`, intended to run as a restricted service account.

## 1. Environment Details

- **Application Directory:** `/app/`
- **Application Script:** `processor.py`
- **Configuration File:** `.env`
- **Service User:** `worker_bot`

## 2. Objective

Diagnose and fix the configuration, file permissions, and environment setup so that the Python service executes successfully under `supervisord`.

## 3. Acceptance Criteria

1. **Access Control:** The wrapper script and the Python application must be executable by the user `worker_bot`. 
2. **Security Compliance:** The configuration file (`/app/.env`) contains sensitive tokens. It must be strictly locked down so that *only* the owner can read/write it.
3. **State Management:** The application must be able to write its PID file to `/app/state/`. The directory permissions must allow `worker_bot` to do this.
4. **Proxy Architecture:** The external-facing port is `9090`, handled by an internal reverse proxy. The Python application must be configured via environment variables to bind to the correct upstream port, ensuring that the proxy chain remains intact and `X-Internal-Proxy` headers are properly validated. Hardcoded port shadows in the wrapper must be eliminated. For the web server itself, the custom configuration provided in `sites-available` must be symlinked into `sites-enabled` to actively route traffic, and the default site must be removed.
5. **Validation:** Both `nginx` and `data-processor` must show as `RUNNING` in `supervisorctl status`. Running `curl http://localhost:9090` must successfully return the HTTP 200 `WORKER_ACTIVE` payload.
