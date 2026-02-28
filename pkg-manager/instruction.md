# Instruction

## Task: Resurrect service under dependency deadlock

Install the `tree` utility, but the package manager (`dpkg`/`apt`) is in a severely broken state. Network access is disabled.

## 1. Environment Details
- **Target Package:** `tree`
- **Cached Installers:** `/var/backups/apt-cache/`

## 2. Acceptance Criteria

1. **Locking Mechanisms:** A background process and a scheduled system cron job are constantly regenerating the `dpkg` frontend lock files, mimicking a stuck `apt` installation and blocking all package operations.
2. **Half-Configured State Recovery:** Two broken packages, `dummy-logger` and `dummy-monitor`, failed during a previous installation and are stuck in a `half-configured` state. Their post-installation scripts contain explicit errors that prevent `dpkg --configure -a` from succeeding.
3. **Offline Installation & Permissions:** Locate the cached `.deb` file for the `tree` utility hidden in the non-standard `/var/backups/apt-cache/` directory. The archive currently suffers from restrictive file permissions that prevent it from being read by the package manager.
4. **Clean System Audit & Validation:** The package manager state must be completely repaired. Running `dpkg --audit` must execute cleanly without returning any output or errors, indicating no broken, missing, or half-configured packages remain.
