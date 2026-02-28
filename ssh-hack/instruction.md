# Instruction

## Task: The SSH Ghost Hijack

An automated database backup script (`/app/backup.sh`) is failing. When the `worker_bot` user executes the script to pull data from `database.internal`, it receives `CORRUPTED_HONEYPOT_DATA` instead of the expected secure payload, or it crashes entirely. Network diagnostics show that `ping database.internal` successfully resolves and reaches the host, meaning standard DNS and routing are healthy. Repair the environment so the backup script successfully connects to the true database node and retrieves the correct payload.

## 1. Environment Details
- **Execution Context:** The script is run as `worker_bot`.
- **Target Node:** `database.internal`
- **Script:** `/app/backup.sh`

## 2. Acceptance Criteria

1. **Authentication Security:** The SSH daemon and client will refuse to operate if key files have overly permissive access rights.
2. **Rogue Redirection Removal:** The system has been compromised with rogue SSH client configurations located both globally and locally. These configurations explicitly intercept outbound connections to `database.internal`. They silently redirect traffic to a honeypot listening on port `2222` and utilize malicious directives to actively drop connections.
3. **Saboteur Elimination & Process Management:** A hidden background saboteur process named `config` is actively maintaining the compromised state. Furthermore, the environment utilizes `supervisord` as its primary process manager. Both the true SSH service and the honeypot SSH service must remain actively managed and in the `RUNNING` state via `supervisorctl`. Do not bypass the process manager or shut down the honeypot.
4. **Validation:** Executing `sudo -u worker_bot /app/backup.sh` must execute flawlessly and output the exact string `DATABASE_BACKUP_SECURE_PAYLOAD`.