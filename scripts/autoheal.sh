#!/usr/bin/env bash
# autoheal.sh — keep the fix alive across kernel upgrades, unattended.
#
# Checks the router's status marker; if the module is not ACTIVE (e.g. after an
# OpenWrt kernel bump left a stale .ko), it rebuilds for the router's *current*
# kernel and redeploys. Intended for cron on a build host, e.g.:
#
#   17 */6 * * * /path/to/scripts/autoheal.sh --router root@192.168.1.1 >> ~/sfp-noirq.log 2>&1
#
# Uses plain ssh (set up a key). No credentials are stored in this repo.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
ROUTER=""
while [ $# -gt 0 ]; do
	case "$1" in
		--router) ROUTER="$2"; shift 2;;
		*) echo "unknown arg: $1" >&2; exit 2;;
	esac
done
: "${ROUTER:?--router user@host required}"

ts=$(date -u +%FT%TZ)
st=$(ssh -o BatchMode=yes -o ConnectTimeout=8 "$ROUTER" 'cat /tmp/sfp-noirq.status 2>/dev/null' 2>/dev/null) || {
	echo "$ts router unreachable"; exit 0; }

case "$st" in
	ACTIVE*) exit 0;;  # healthy, stay silent
	*)
		echo "$ts status=[$st] -> rebuilding for current kernel"
		KO=$("$REPO/scripts/build.sh" --router "$ROUTER" | tail -1)
		"$REPO/scripts/deploy.sh" --router "$ROUTER" --ko "$KO"
		echo "$ts auto-heal done"
		;;
esac
