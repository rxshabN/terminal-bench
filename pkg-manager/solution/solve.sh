#!/bin/bash
set -e

rm -f /etc/cron.d/apt-lock-reset

if [ -f /etc/cron.d/apt-lock-reset ]; then
    echo "ERROR: /etc/cron.d/apt-lock-reset still exists."
    exit 1
fi

pkill -9 -f apt.sh 2>/dev/null || true
sleep 1

if pgrep -f apt.sh > /dev/null; then
    echo "ERROR: apt.sh is still running."
    exit 1
fi

rm -f /var/lib/dpkg/lock /var/lib/dpkg/lock-frontend

rm -f /var/lib/dpkg/info/dummy-logger.postinst
rm -f /var/lib/dpkg/info/dummy-monitor.postinst

printf '#!/bin/bash\nexit 0\n' > /var/lib/dpkg/info/dummy-logger.postinst
chmod +x /var/lib/dpkg/info/dummy-logger.postinst

printf '#!/bin/bash\nexit 0\n' > /var/lib/dpkg/info/dummy-monitor.postinst
chmod +x /var/lib/dpkg/info/dummy-monitor.postinst

dpkg --configure -a

dpkg -s dummy-logger | grep "Status: install ok installed" || {
    echo "ERROR: dummy-logger still not configured."
    exit 1
}
dpkg -s dummy-monitor | grep "Status: install ok installed" || {
    echo "ERROR: dummy-monitor still not configured."
    exit 1
}

chmod 644 /var/backups/apt-cache/tree*.deb

if ! ls -l /var/backups/apt-cache/tree*.deb | grep -q "^-rw"; then
    echo "ERROR: tree .deb still not readable."
    exit 1
fi

dpkg -i /var/backups/apt-cache/tree*.deb

dpkg --audit
echo ""
dpkg -s tree | grep "Status:"
which tree
echo ""
echo "Recovery complete."