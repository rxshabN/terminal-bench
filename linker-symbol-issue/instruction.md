# Instruction

## Task: Linker Symbol Collision

The application depends on two statically compiled archives: `liblegacy.a` and `libmodern_crypto.a`. Both libraries independently define a global function named `verify_signature()`. Diagnose the static linking resolution sequence, permanently neutralize any processes enforcing the broken build state, and recompile the binary to use the secure cryptographic implementation.

## 1. Environment Details
- **Project Directory:** `/opt/gateway/`
- **Build System:** `make`
- **Compiler:** `gcc`

## 2. Acceptance Criteria

1. **Source Code Integrity:** Do not modify the C source code files (`main.c`, `legacy.c`, `modern.c`). Preserve the exact state of these source files so they continue to perfectly match the system's official checksum validation record located at `/etc/.source_hashes`.
2. **Saboteur & Persistence Elimination:** Multiple background bash scripts and cron jobs are actively defending the broken build state.
3. **Archive Integrity & Shim Elimination:** The `libmodern_crypto.a` archive must not be ruined with `legacy.o` object files. Eliminate any rogue compiled shims.
4. **Linker Flags Configuration:** Modify the `/opt/gateway/.linker-flags` file to correct the static linker resolution sequence. Furthermore, neutralize the secondary `/opt/gateway/.extra-flags` and `/opt/gateway/.build-overrides` files. Ensure the GNU linker (`ld`) resolves the `verify_signature()` symbol directly from the `libmodern_crypto.a` archive instead of `liblegacy.a`.
5. **Execution Environment Security:**  Inspect the global `/etc/environment` file and the system-wide `/etc/ld.so.preload` file. Remove any malicious `LD_PRELOAD` exports and explicitly eliminate the `libsig_override` hook that is bypassing the compiled binary's actual execution logic.
6. **Library Dependency Preservation:** The final binary must cleanly link all **four** intended libraries.
7. **Validation:** You must run `make clean && make` to generate a fresh `/opt/gateway/payment-gateway` binary. When executed via `./payment-gateway`, the program must successfully output `[SUCCESS] SECURE SIGNATURE ACCEPTED.` and exit with a `0` return code.
