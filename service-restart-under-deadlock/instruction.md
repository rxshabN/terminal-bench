# Instruction

## Task: Resurrect service under dependency deadlock

A multi-service stack containing Nginx, Python API and Redis is down. `curl localhost` returns a 502 Bad Gateway. The system has been partially corrupted: standard log reading binaries (`cat`, `tail`, `less`) are returning segmentation faults, and a background process is continuously disrupting the API service.

## Environment Details

- **Application Directory:** `/app/`
- **Supervisor Config:** `/etc/supervisor/conf.d/supervisord.conf`
- **Services:** `nginx`, `redis`, `api`, `rogue-restarter`

## Acceptance Criteria

1. **Masked Dependency & Network Sabotage:** The Redis caching service is failing to boot due to an underlying system permissions block on its binary. Furthermore, a scheduled system task is periodically injecting firewall rules (`iptables`) that block access to the Redis port (`6379`).
2. **Deadlock & Authentication Resolution:** The Python API strictly requires an active, unauthenticated Redis instance to boot. Inspect and modify the custom Redis configuration to remove any access controls.
3. **Rogue Process Elimination:** A rogue process is actively sabotaging the environment and reversing fixes. Kill the running instance at the OS level and completely remove its configuration from the process manager.
4. **Web Server Configuration Integrity:** Conflicting server block definitions prevent the proxy from applying configuration reloads.
5. **Service Port Alignment:** There is a routing mismatch between the proxy and the backend. You must ensure that both the `nginx` reverse proxy target (`proxy_pass`) and the `supervisor` environment variable definition for the API are strictly aligned to communicate over port `8080`.
6. **Validation:** `supervisorctl status` must show `nginx`, `redis`, and `api` as `RUNNING`. The rogue service must NOT be running. `curl http://localhost` must successfully return `API_ACTIVE`.
