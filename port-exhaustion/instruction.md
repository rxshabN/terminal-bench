# Instruction

## Task: Ephemeral Port Exhaustion

A background Python worker (`/opt/metrics-forwarder.py`) is making hundreds of HTTP requests per second to a local API (`/opt/api-server.py`). However, instead of reusing its connections, it is tearing down the TCP socket after every single request. This is leaving thousands of dead sockets in the `TIME_WAIT` state, rapidly exhausting the host's ephemeral port range. Diagnose the network state, neutralize the system protections forcing the bad configuration, and enable proper connection pooling. 

## 1. Environment Details
- **Client Script:** `/opt/metrics-forwarder.py`
- **Server Script:** `/opt/api-server.py`
- **Configuration:** `/etc/forwarder/config.yaml`
- **Process Manager:** `supervisord`

## 2. Acceptance Criteria

1. **Application Integrity:** Do not modify the Python application code (`/opt/api-server.py` or `/opt/metrics-forwarder.py`).
2. **Saboteur & Persistence Elimination:** A swarm of background bash scripts is actively enforcing the broken state.
3. **Process Manager & Configuration Patching:** Resolve the configuration issues at two levels:
    * **Environment Overrides:** The process manager is actively forcing the binaries to load decoy parameters via environment variables (specifically `FORWARDER_KEEPALIVE`, `BULK_KEEPALIVE`, and `STREAM_KEEPALIVE`).
    * **YAML Schemas:** Update the entire suite of client configuration files in the `/etc/forwarder/` directory. In all active configs, enable HTTP Keep-Alives (`keepalive: true`) and expand the socket pool size (`pool_size: 100`).
4. **Kernel Networking Tuning:** Widen the available ephemeral port range, drastically lower the `tcp_fin_timeout` to no more than `30` seconds to aggressively force state transitions, and explicitly enable global `tcp_tw_reuse` (strictly set to `1`, avoiding newer loopback-only modes like `2`) for safe socket recycling.
5. **Service Uptime & Validation:** Restart all three impacted data-pipeline services to apply the changes. All services must remain actively managed and in the `RUNNING` state. The validation script will measure the growth rate of sockets in the `TIME_WAIT` state; the count must actively drop or stabilize.
