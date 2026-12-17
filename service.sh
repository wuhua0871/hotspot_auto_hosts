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

HAH_DAEMON=1
. "$MODDIR/bin/ctl.sh" __source_only__

if old_pid="$(is_daemon_running 2>/dev/null)"; then
    if [ "$old_pid" != "$$" ]; then
        exit 0
    fi
fi
write_pid_file "$$"
MAIN_PID=$$

trap 'rm -f "$PID_FILE"; exit 0' INT TERM

if [ "$1" != "--reload" ]; then
    while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; do
        sleep 3
    done
fi

init_hosts_target
ensure_defaults
migrate_rules >/dev/null 2>&1
load_settings
log_msg "Daemon started (PID=$$, MODE=$HOSTS_MODE, ENABLED=$ENABLED)"

# Low-frequency safety net: re-probe remembered devices whose network is back (one wake-up / 5 min).
(
    while sleep 300; do
        kill -0 "$MAIN_PID" 2>/dev/null || exit 0
        periodic_tick
    done
) </dev/null >/dev/null 2>&1 &

paused_flushed=0

while true; do
    load_settings

    if [ "$ENABLED" != "1" ]; then
        if [ "$paused_flushed" = "0" ]; then
            flush_state_to_hosts
            paused_flushed=1
        fi
        sleep 10
        continue
    fi
    paused_flushed=0

    scan_neighbors

    start_ts="$(now_epoch)"

    # Neighbor events feed the matcher and also trigger lightweight network-change checks
    # (connecting to any Wi-Fi triggers a gateway ARP event within ~1s, with zero extra wakeups).
    ip -4 monitor neigh 2>/dev/null | while read -r a b c rest; do
        if [ "$b" = "dev" ] && is_ipv4 "$a"; then
            on_live_neighbor "$a" "$c" "$(extract_mac_from_rest "$rest")" "$(extract_state_from_rest "$rest")"
        fi
    done

    end_ts="$(now_epoch)"
    elapsed=$((end_ts - start_ts))

    if [ "$elapsed" -lt 5 ]; then
        sleep "${POLL_INTERVAL:-15}"
    else
        log_msg "ip monitor exited; reconnecting in 5s"
        sleep 5
    fi
done
