#!/bin/sh
# detect-irq.sh — run this ON the router (OpenWrt/BusyBox sh).
#
# Samples /proc/interrupts over a few seconds and reports the fastest-growing
# IRQ lines, highlighting SFP presence lines (mod-def0). A presence line firing
# more than a few times per second while the fibre is up is the electrical
# chatter that causes spurious "module removed" events.
#
# Usage:  ./detect-irq.sh [seconds]   (default 5)
#
# The number in the first column of the flagged line is the IRQ to feed to the
# sfp-noirq module (insmod sfp-noirq irq=<N>) or to scripts/deploy.sh.

SECS="${1:-5}"

snapshot() { awk 'NR>1{c=0; for(i=2;i<=NF;i++){if($i ~ /^[0-9]+$/)c+=$i; else break}; name=""; for(i++;i<=NF;i++)name=name" "$i; gsub(/^ +/,"",name); sub(/:/,"",$1); print $1, c, name}' /proc/interrupts; }

echo "Sampling /proc/interrupts for ${SECS}s ..."
A=$(snapshot)
sleep "$SECS"
B=$(snapshot)

printf '\n%-6s %-12s %s\n' "IRQ" "events/s" "name"
printf '%s\n' "----- ------------ --------------------------------"
echo "$B" | while read -r irq cnt name; do
	a=$(echo "$A" | awk -v i="$irq" '$1==i{print $2}')
	[ -n "$a" ] || a=0
	rate=$(( (cnt - a) / SECS ))
	[ "$rate" -gt 0 ] && printf '%-6s %-12s %s\n' "$irq" "$rate" "$name"
done | sort -k2 -nr

echo
echo "== SFP presence lines (candidates for suppression) =="
found=0
echo "$B" | while read -r irq cnt name; do
	case "$name" in
		*mod-def0*|*mod_def0*|*MOD-ABS*|*modabs*)
			a=$(echo "$A" | awk -v i="$irq" '$1==i{print $2}'); [ -n "$a" ] || a=0
			rate=$(( (cnt - a) / SECS ))
			printf '  IRQ %s (%s): %s events/s' "$irq" "$name" "$rate"
			if [ "$rate" -gt 1 ]; then echo "   <-- CHATTERING, suppress with: insmod sfp-noirq irq=$irq"
			else echo "   (quiet)"; fi
			;;
	esac
done
