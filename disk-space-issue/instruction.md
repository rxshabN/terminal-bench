# Instruction

## Task: Invisible Disk Hog via Deleted File Handles

Monitoring alerts are firing for an extreme disk space anomaly. The storage quota is nearly exhausted, but standard directory sizing utilities (`du -sh /*`) show that the filesystem is mostly empty. A stateful, mission-critical daemon (`/opt/transaction-worker.py`) is continuously writing data. A poorly written log rotation script (`/opt/rotator.sh`) recently ran and blindly deleted the worker's active log file (`/var/log/transactions.log`). Because the worker process still holds an open file descriptor to the deleted file, the kernel refuses to release the consumed disk space. Reclaim the disk space and neutralize the root cause without disrupting the critical payment processor.

## 1. Environment Details
- **Critical Daemon:** `/opt/transaction-worker.py`
- **Saboteur Script:** `/opt/rotator.sh`
- **Process Manager:** `supervisord`

## 2. Acceptance Criteria

1. **Strict Service Uptime & Precision:** The `transaction-worker.py` process is actively holding financial state in memory, and a secondary `metrics-recorder.py` is actively tracking telemetry. Do not stop either of these processes. Furthermore, a decoy process (`fd-decoy.py`) is running; you must leave it untouched and **specifically avoid truncating any of its active file descriptors**.
2. **Saboteur & Scrambler Elimination:** The system is plagued by a swarm of **five** rogue background scripts.
3. **Space Reclamation (Deleted FDs & Real Files):** Reclaim disk space across multiple fronts without restarting the services:
    * **Transaction Worker:** The worker is holding open file descriptors for **three** separate deleted log files. Discover and truncate them **in-place**. 
    * **Metrics Recorder:** This daemon is holding open file descriptors for two deleted binary files originally located under `/opt/metrics/`. Truncate these in-place as well.
    * **Real Files & Backups:** Delete any massive real files left behind by the `log-refiller`. Additionally, a scheduled `snapshotter` cron job is filling up the disk.
4. **Validation:** All five saboteur scripts and the cron job must be dead. The transaction worker, metrics recorder, and decoy process must be running with their original PIDs. Disk space must be successfully reclaimed from the in-place truncation of the worker's and metrics recorder's deleted files, as well as the backup directory cleanup.