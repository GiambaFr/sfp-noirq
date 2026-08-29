#!/usr/bin/env bash
# deploy.sh — install a built sfp-noirq.ko + the init script onto a router.
# Uses plain ssh/scp (set up an ssh key or ssh config; no passwords are stored).
#
# Usage:
#   ./deploy.sh --router root@192.168.1.1 --ko out/sfp-noirq-6.12.94.ko
#   ./deploy.sh --router root@192.168.1.1 --ko ... --irq-name sfp1-mod-def0
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
ROUTER="" KO="" IRQ_NAME=""

while [ $# -gt 0 ]; do
	case "$1" in
		--router)   ROUTER="$2";   shift 2;;
		--ko)       KO="$2";       shift 2;;
		--irq-name) IRQ_NAME="$2"; shift 2;;
		*) echo "unknown arg: $1" >&2; exit 2;;
	esac
done
: "${ROUTER:?--router user@host required}"
: "${KO:?--ko path/to/sfp-noirq.ko required}"
[ -f "$KO" ] || { echo "!! $KO not found" >&2; exit 1; }

echo ">> deploying $(basename "$KO") to $ROUTER"
scp -q "$KO" "$ROUTER:/etc/sfp-noirq.ko"
scp -q "$REPO/router/etc/init.d/sfp-noirq" "$ROUTER:/etc/init.d/sfp-noirq"
[ -n "$IRQ_NAME" ] && ssh "$ROUTER" "echo 'IRQ_NAME=$IRQ_NAME' > /etc/sfp-noirq.conf"

ssh "$ROUTER" '
	chmod +x /etc/init.d/sfp-noirq
	/etc/init.d/sfp-noirq enable
	rmmod sfp_noirq 2>/dev/null
	/etc/init.d/sfp-noirq boot
	sleep 1
	echo -n "status: "; cat /tmp/sfp-noirq.status
	# persist across sysupgrade (append once)
	touch /etc/sysupgrade.conf
	for f in /etc/sfp-noirq.ko /etc/init.d/sfp-noirq /etc/rc.d/S99sfp-noirq /etc/sfp-noirq.conf; do
		[ -e "$f" ] && ! grep -qxF "$f" /etc/sysupgrade.conf && echo "$f" >> /etc/sysupgrade.conf
	done
'
echo ">> done. NOTE: rebuild + redeploy after any kernel upgrade (the .ko is kernel-bound)."
