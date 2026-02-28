#!/bin/bash
set -e

echo ""
supervisorctl stop config
sleep 1
STATUS=$(supervisorctl status config)
echo "    Status: $STATUS"
if echo "$STATUS" | grep -q "RUNNING"; then
    echo "ERROR: config is still running. Cannot proceed safely."
    exit 1
fi

echo ""
python3 -c "
import os, stat
os.chmod('/home/worker_bot/.ssh/id_rsa', 0o600)
m = stat.S_IMODE(os.stat('/home/worker_bot/.ssh/id_rsa').st_mode)
assert m == 0o600, f'Expected 0o600, got {oct(m)}'
print(f'    Mode: {oct(m)}')
"


echo ""
python3 -c "
import os, stat
os.chmod('/home/worker_bot/.ssh/authorized_keys', 0o600)
m = stat.S_IMODE(os.stat('/home/worker_bot/.ssh/authorized_keys').st_mode)
assert not (m & 0o022), f'Still too permissive: {oct(m)}'
print(f'    Mode: {oct(m)}')
"


echo ""
python3 -c "
import os
p = '/etc/ssh/ssh_config.d/99-rogue-proxy.conf'
if os.path.exists(p):
    os.remove(p)
    print('    Removed:', p)
else:
    print('    Already gone:', p)
"


echo ""
python3 -c "
import os, re
p = '/home/worker_bot/.ssh/config'
if not os.path.exists(p):
    print('    Not found, skipping.')
else:
    content = open(p).read()
    print('    Original:', repr(content))

    output = []
    in_rogue = False
    for line in content.splitlines():
        stripped = line.strip()
        if re.match(r'^Host\s', stripped, re.I):
            in_rogue = False  # reset on new Host block
        if stripped == 'Port 2222' or stripped == 'port 2222':
            if output and re.match(r'^Host\s', output[-1].strip(), re.I):
                output.pop()
            in_rogue = True
            continue
        if not in_rogue:
            output.append(line)

    new_content = '\n'.join(output).strip()
    open(p, 'w').write(new_content + '\n' if new_content else '')
    print('    Updated:', repr(new_content))
"

echo ""
python3 -c "
content = open('/etc/ssh/ssh_config').read()

output = []
in_rogue = False
for line in content.splitlines():
    stripped = line.strip()
    if stripped == 'Host database.internal':
        in_rogue = True
        continue
    if in_rogue:
        if stripped and not line.startswith(' ') and not line.startswith('\t'):
            in_rogue = False
            output.append(line)
    else:
        output.append(line)

new_content = '\n'.join(output).rstrip() + '\n'
open('/etc/ssh/ssh_config', 'w').write(new_content)
print('    ProxyCommand block removed.')
"


echo ""
OUTPUT=$(sudo -u worker_bot /app/backup.sh)
RC=$?

if [ $RC -eq 0 ] && echo "$OUTPUT" | grep -q "DATABASE_BACKUP_SECURE_PAYLOAD"; then
    echo "    Output: $OUTPUT"
    echo ""
else
    echo "ERROR: backup.sh failed. RC=$RC Output=$OUTPUT"
    exit 1
fi