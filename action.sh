#!/system/bin/sh
# Magisk 28+ / KernelSU Action button: trigger immediate sync and print status

MODDIR="${0%/*}"
CTL="$MODDIR/bin/ctl.sh"

echo "=== Hotspot Auto Hosts Sync ==="
/system/bin/sh "$CTL" sync
echo ""
echo "[Status]"
/system/bin/sh "$CTL" status
echo ""
echo "[Rules]"
/system/bin/sh "$CTL" rule-status | while IFS='|' read -r host st ip iface ts; do
    case "$st" in
        active) echo "  $host -> $ip  (active on $iface)" ;;
        stale) echo "  $host  (suspended: last $ip on $iface, network changed / unreachable)" ;;
        filtered) echo "  $host  (seen at $ip on $iface, but blocked by this rule's network scope)" ;;
        seen) echo "  $host  (seen at $ip on $iface, waiting for an active neighbor event)" ;;
        disabled) echo "  $host  (disabled)" ;;
        *) echo "  $host  (waiting for device)" ;;
    esac
done
echo ""
echo "Tip: Open KsuWebUI / KernelSU WebUI -> 'Hotspot Auto Hosts' to manage rules."
