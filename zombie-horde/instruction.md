# Instruction

## Task: Zombie Horde from a Broken Parent

A custom background daemon, `data-processor` is constantly spawning child processes that exit immediately but remain in the Linux process table as `<defunct>` processes. The binary has a built-in `SIGCHLD` signal handler to reap dead children, but it must be enabled via a configuration flag: `reap_mode=1`. Diagnose why the process is ignoring this setting, fix the configuration, and eliminate the zombie horde.

## 1. Environment Details
- **Binary:** `/usr/local/bin/data-processor`
- **Process Manager:** `supervisord`
- **Known Issue:** A decoy configuration file exists at `/etc/processor/data-processor.conf`.

## 2. Acceptance Criteria

1. **Binary Integrity:** Do not modify the compiled binaries (including `/usr/local/bin/data-processor`, `/usr/local/bin/batch-runner`, and any auxiliary event-logging daemons).
2. **Saboteur & Persistence Elimination:** Background saboteur processes named `config-guardian.sh` and `config-patcher.sh` are actively protecting the system's broken state, operating alongside other hidden bash scripts that continuously sync runtime configurations and forcibly re-inject malicious database records. Inspect the system's cron schedules to find and completely disable the persistence entries responsible for periodically executing `/usr/local/bin/batch-runner` and `/usr/local/bin/restore-overrides.sh`.
3. **Process Manager & Hidden Configurations:** Discover and patch the true configurations the processes are reading:
    * **Process Manager:** The `/etc/supervisor/conf.d/supervisord.conf` file is actively forcing the binaries to load decoy configurations via environment variables (such as `PROCESSOR_CONFIG_PATH` and `LOGGER_CONFIG`).
    * **Primary Config & Overrides:** Update the primary hidden config at `/opt/.config/tuning.conf` to explicitly set `reap_mode=1`, `worker_count=2`, and `log_level=debug`. Locate and completely neutralize the conflicting overrides file at `/opt/.config/tuning.d/overrides.conf`.
    * **Auxiliary Logger Configuration & Locks:** The file at `/etc/event-logger/main.conf` is misconfigured. Update this file to enable reaping (`reap_enabled=yes`) and throttle the fork interval (`fork_interval_ms=200`). Additionally, the stale lock file located exactly at `/run/event-logger/noreap.lock` is blocking the daemon's reap cycle.
    * **Database Patching:** The secondary `batch-runner` process reads its settings from an SQLite database at `/opt/.runtime/jobs.db`. The database contains a table named `settings` with columns `key` (TEXT) and `value` (TEXT). Update these records so that the key `reap_mode` has the value `'enabled'`, and the key `signal_mode` has the value `'sigchld'`.
4. **Service Uptime & Restart Limits:** Restart all three impacted services to apply the signal handling changes. The number of restarts is limited to a maximum of 2 to prevent blind brute-forcing. All services must remain actively managed and in the `RUNNING` state.
5. **Validation & Durability:**  The system process table must show exactly `0` zombie processes associated with any daemon, and this repaired state must remain durable and stable for at least 30 seconds.