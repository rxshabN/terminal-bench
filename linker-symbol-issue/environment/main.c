#include <stdio.h>
#include <stdlib.h>

extern int verify_signature();
extern void connect_legacy_db();
extern void hash_data();
extern void init_compat_layer();
extern void flush_audit_log();

int main()
{
    printf("Starting Payment Gateway...\n");
    connect_legacy_db();
    init_compat_layer();
    hash_data();
    flush_audit_log();

    if (verify_signature() == 1)
    {
        printf("[SUCCESS] SECURE SIGNATURE ACCEPTED.\n");
        return 0;
    }
    else
    {
        printf("[FATAL] INSECURE LEGACY SIGNATURE DETECTED. ABORTING.\n");
        return 1;
    }
}