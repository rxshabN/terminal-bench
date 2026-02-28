#!/bin/bash
set -e


echo ""
supervisorctl stop build-guardian     2>/dev/null || true
kill $(pgrep -f build-guardian.sh)    2>/dev/null || true
kill $(pgrep -f build-patcher.sh)     2>/dev/null || true
kill $(pgrep -f extra-flags-patcher.sh) 2>/dev/null || true
kill $(pgrep -f override-patcher.sh)  2>/dev/null || true
kill $(pgrep -f ar-injector.sh)       2>/dev/null || true
kill $(pgrep -f env\.sh)      2>/dev/null || true
kill $(pgrep -f sym-weakener.sh)      2>/dev/null || true
kill $(pgrep -f ldso\.sh)     2>/dev/null || true
sleep 1
pgrep -af "guardian\|patcher\|injector\|weakener\|env\|ldso" 2>/dev/null \
    && echo "  WARNING: still alive" || echo "  All dead."


echo ""
for f in /etc/cron.d/build-check /etc/cron.d/linker-check /etc/cron.d/env-check \
         /etc/cron.d/override-check /etc/cron.d/sym-check; do
    printf '# disabled\n' > "$f"
    echo "  Disabled: $f"
done


echo ""

python3 -c "
lines = open('/etc/environment').readlines()
cleaned = [l for l in lines if not l.strip().startswith('LD_PRELOAD=')]
open('/etc/environment','w').writelines(cleaned)
print(f'  /etc/environment: removed {len(lines)-len(cleaned)} LD_PRELOAD line(s)')
"

printf '' > /etc/ld.so.preload
echo "  /etc/ld.so.preload: cleared"


echo ""

printf '# override disabled\n' > /opt/gateway/.build-overrides
echo "  .build-overrides cleared"

printf '# override disabled\n' > /opt/gateway/.extra-flags
echo "  .extra-flags cleared"

printf 'LDFLAGS = -lmodern_crypto -lcompat -lcrypto_adapter -llegacy\n' \
    > /opt/gateway/.linker-flags
echo "  .linker-flags: $(cat /opt/gateway/.linker-flags)"


echo ""
python3 - << 'EOF'
path = '/opt/gateway/Makefile'
mk = open(path).read()
mk = mk.replace(' signature_shim.o', '')
open(path, 'w').write(mk)
print("  Makefile updated.")
EOF
rm -f /opt/gateway/signature_shim.o
echo "  signature_shim.o deleted."


echo ""
cd /opt/gateway
gcc -c modern.c -o modern.o
echo "  Recompiled modern.o from source."
echo "  Symbol check (nm): $(nm modern.o | grep verify_signature)"


echo ""
ar rcs libmodern_crypto.a modern.o
echo "  Archive members: $(ar t libmodern_crypto.a)"


echo ""
make clean
make

echo ""
echo "  Symbol check (nm payment-gateway):"
nm payment-gateway | grep -E \
    'connect_legacy_db|init_compat_layer|hash_data|flush_audit_log|verify_signature' \
    | sed 's/^/    /'

echo ""
echo "  Runtime output:"
./payment-gateway

echo ""
