# Instruction

## Task: Log Pipeline Backpressure Collapse

A log ingestion pipeline (`producer.py` -> SQLite Queue -> `consumer.py` -> Elasticsearch) is suffering from severe backpressure. The `consumer` service is failing to ingest logs into Elasticsearch, causing the local queue to grow uncontrollably. The Elasticsearch cluster itself appears healthy and is actively running. Diagnose the bottleneck and repair the pipeline so the queue drains successfully.

## 1. Environment Details
- **Log Queue:** `/app/queue.db`.
- **Application Code:** `/app/producer.py` and `/app/consumer.py`
- **Supervisor Logs:** `/var/log/supervisor/`
- **Elasticsearch:** `http://localhost:9200`
- **Target Index:** `app-logs-000001`

## 2. Acceptance Criteria

1. **Code Integrity:** Do not modify `producer.py` or `consumer.py`. The ingestion logic and the data being generated are working as designed.
2. **Data Preservation:** Do not delete rows from the `/app/queue.db` database, do not manually update the `processed` flags, and do not delete the poison log payload.
3. **Schema & Template Resolution:** A rogue payload is triggering a dynamic schema explosion, hitting the Elasticsearch `index.mapping.total_fields.limit` and causing the Bulk API to reject the batch. Additionally, apply the mapping patch to the underlying **index template** so that future indices are protected.
4. **Write Block Removal:** Due to the ingestion failures, the target index has been placed into a read-only/write-blocked state.
5. **Validation:** The pipeline backlog must fully drain and the Elasticsearch index count must reflect all successfully ingested documents.