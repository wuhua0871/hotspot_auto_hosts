#!/system/bin/sh
# Magisk 28+ / KernelSU Action button: trigger immediate sync and print status

MODDIR="${0%/*}"
CTL="$MODDIR/bin/ctl.sh"

echo "=== Hotspot Auto Hosts Sync ==="
/system/bin/sh "$CTL" sync >/dev/null 2>&1
echo ""
echo "[Status]"
/system/bin/sh "$CTL" status
echo ""
echo "[Active /etc/hosts Entries]"
managed="$(/system/bin/sh "$CTL" list-managed)"
if [ -n "$managed" ]; then
    echo "$managed" | while IFS='|' read -r host ip iface mac ts; do
        echo "  $host -> $ip  (iface: ${iface:-unknown}, MAC: ${mac:-unknown})"
    done
else
    echo "  (No active entries yet. Enable/add a rule in KsuWebUI and connect your device.)"
fi
echo ""
echo "Tip: Open KsuWebUI / KernelSU WebUI -> 'Hotspot Auto Hosts' to manage rules."
