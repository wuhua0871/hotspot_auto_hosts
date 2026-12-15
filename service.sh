#!/system/bin/sh
# Hotspot Auto Hosts background daemon (late_start service)

PATH="/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH"
export PATH

MODDIR="${0%/*}"
case "$MODDIR" in
    /*) ;;
    *) MODDIR="$(pwd)/$MODDIR" ;;
esac
[ -d "$MODDIR" ] || MODDIR="/data/adb/modules/hotspot_auto_hosts"

. "$MODDIR/bin/ctl.sh" __source_only__

if old_pid="$(is_daemon_running 2>/dev/null)"; then
    if [ "$old_pid" != "$$" ]; then
        exit 0
    fi
fi
printf '%s\n' "$$" > "$PID_FILE"

trap 'rm -f "$PID_FILE"; exit 0' INT TERM

init_hosts_target

if [ "$1" != "--reload" ]; then
    while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; do
        sleep 3
    done
fi

load_settings
log_msg "Daemon started (PID=$$, MODE=$HOSTS_MODE, ENABLED=$ENABLED)"

while true; do
    load_settings

    if [ "$ENABLED" != "1" ]; then
        sleep 10
        continue
    fi

    scan_neighbors

    start_ts="$(date '+%s' 2>/dev/null || echo 0)"

    ip -4 monitor neigh 2>/dev/null | while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        mac="$(extract_mac_from_rest "$rest")"
        state="$(extract_state_from_rest "$rest")"
        process_neighbor_event "$ip" "$iface" "$mac" "$state" "live"
    done

    end_ts="$(date '+%s' 2>/dev/null || echo 0)"
    elapsed=$((end_ts - start_ts))

    if [ "$elapsed" -lt 5 ]; then
        sleep "${POLL_INTERVAL:-15}"
    else
        log_msg "ip monitor exited; reconnecting in 5s"
        sleep 5
    fi
done
