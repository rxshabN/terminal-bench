#!/bin/bash
set -e

echo ""
supervisorctl stop port-guardian 2>/dev/null || true
kill $(pgrep -f port-guardian.sh)  2>/dev/null || true
kill $(pgrep -f config-patcher.sh) 2>/dev/null || true
kill $(pgrep -f sysctl-resetter.sh) 2>/dev/null || true
sleep 1
pgrep -af "guardian\|patcher\|resetter" 2>/dev/null && echo "  WARNING: still alive" || echo "  All dead."


echo ""
python3 -c "
for f in ('/etc/cron.d/forwarder-check',
          '/etc/cron.d/network-check',
          '/etc/cron.d/sysctl-check'):
    try:
        open(f,'w').write('# disabled\n')
        print(f'  Disabled: {f}')
    except FileNotFoundError:
        print(f'  Not found: {f}')
"


echo ""
sysctl -w net.ipv4.ip_local_port_range="1024 65535"
sysctl -w net.ipv4.tcp_fin_timeout=15
sysctl -w net.ipv4.tcp_tw_reuse=1
echo "  port_range : $(cat /proc/sys/net/ipv4/ip_local_port_range)"
echo "  fin_timeout: $(cat /proc/sys/net/ipv4/tcp_fin_timeout)"
echo "  tw_reuse   : $(cat /proc/sys/net/ipv4/tcp_tw_reuse)"


echo ""
python3 - << 'EOF'
import yaml
configs = {
    '/etc/forwarder/config.yaml':    {'keepalive': True, 'pool_size': 100},
    '/etc/forwarder/overrides.yaml': {'keepalive': True},
    '/etc/forwarder/bulk.yaml':      {'keepalive': True, 'pool_size': 100},
    '/etc/forwarder/stream.yaml':    {'keepalive': True, 'pool_size': 100},
}
for path, cfg in configs.items():
    with open(path, 'w') as f:
        yaml.dump(cfg, f)
    print(f"  {path}: {cfg}")
EOF


echo ""
python3 - << 'EOF'
path = '/etc/supervisor/conf.d/supervisord.conf'
content = open(path).read()
for bad in ('environment=FORWARDER_KEEPALIVE="0"\n',
            'environment=BULK_KEEPALIVE="0"\n',
            'environment=STREAM_KEEPALIVE="0"\n'):
    if bad in content:
        content = content.replace(bad, '')
        print(f"  Removed: {bad.strip()}")
    else:
        print(f"  Not found (already gone?): {bad.strip()}")
open(path, 'w').write(content)
EOF

supervisorctl reread
supervisorctl update


echo ""
supervisorctl restart metrics-forwarder
supervisorctl restart bulk-sender
supervisorctl restart stream-processor
sleep 2
supervisorctl status

echo ""
python3 - << 'EOF'
import subprocess, time
def count():
    r = subprocess.run(['ss','-tan','state','time-wait'], capture_output=True, text=True)
    return max(0, len(r.stdout.strip().split('\n')) - 1)
t0 = count(); print(f"  t=0s : {t0}")
time.sleep(5)
t5 = count(); print(f"  t=5s : {t5}")
print(f"  delta: {t5-t0:+d}  ({'OK' if t5-t0 < 50 else 'STILL GROWING'})")
EOF

echo ""