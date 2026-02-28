# Instruction

# Task: Prometheus Metric Cardinality Bomb

A Python service is causing a severe metric cardinality explosion. A rogue endpoint is injecting highly unique IDs into a Prometheus metric label, generating thousands of new time series per minute and threatening to cause an Out-Of-Memory (OOM) crash in the Prometheus TSDB. Mitigate the issue strictly at the infrastructure level.

## 1. Environment Details
- **Prometheus Config:** `/etc/prometheus/prometheus.yml`
- **Application Code:** `/app/app.py`
- **Prometheus URL:** `http://localhost:9090`

## 2. Acceptance Criteria

1. **Application Integrity:** Do not modify the application code (`/app/app.py`), the auxiliary services (`/app/sidecar.py`), or any metric injection scripts located in the `/app/` directory.
2. **Saboteur Elimination:** Hidden background bash scripts are running and interfering with permanent configuration changes.
3. **Zero-Downtime Reconfiguration:** Do not restart the Prometheus process. 
4. **Cardinality Mitigation & Configuration Patching:** Modify `/etc/prometheus/prometheus.yml` to resolve the exploding metrics:
    * **Relabeling:** Explicitly target and `drop` all **4** exploding metric streams (which include user session trackers, API span traces, event stream records, and database query traces). For the database query traces, scope the rule to only discard traces originating from the internal database (`db_host="db.internal"`), preserving legitimate traces from other hosts. Implement these drops using `metric_relabel_configs` to protect the TSDB, and `write_relabel_configs` to stop them from being forwarded to the configured `remote_write` backend endpoint. 
    * **Remote Read:** The configuration contains a malicious or broken `remote_read` block.
5. **Rules & Alerts Patching:** Update or remove the offending rules across all **three** of the YAML files to prevent Prometheus evaluation errors once the underlying metrics are dropped. 
6. **Target Configuration Integrity:** The dynamic file-based discovery configuration located at `/etc/prometheus/targets/sidecar.json` must remain perfectly intact and unmodified.
