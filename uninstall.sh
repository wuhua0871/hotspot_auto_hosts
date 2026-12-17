#!/system/bin/sh
# Hotspot Auto Hosts uninstall script
# Stops the daemon and removes ONLY the lines this module wrote ("<IPv4> <host> # hotspot_auto_hosts")
# from every hosts file it may have used. Everything else is left byte-for-byte untouched.

PATH="/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH"
export PATH

MODDIR="${0%/*}"
case "$MODDIR" in
    /*) ;;
    *) MODDIR="$(pwd)/$MODDIR" ;;
esac
[ -f "$MODDIR/bin/ctl.sh" ] || MODDIR="/data/adb/modules/hotspot_auto_hosts"
[ -f "$MODDIR/bin/ctl.sh" ] || exit 0

. "$MODDIR/bin/ctl.sh" __source_only__

# 1. Stop the daemon (verified by script path + process start time) and its children
stop_daemon

# 2. Strip managed lines, writing in place so bind mounts / other modules' files keep their inode
EMPTY="$RUNTIME_DIR/.empty.$$"
: > "$EMPTY"

clean_target() {
    [ -f "$1" ] || return 0
    is_hosts_writable "$1" || return 0
    grep -qE "$MANAGED_RE" "$1" 2>/dev/null || return 0
    write_managed_block "$1" "$EMPTY"
}

clean_target "/data/adb/modules/hosts/system/etc/hosts"
clean_target "/data/adb/modules/bindhosts/hosts"
clean_target "/data/adb/modules/bindhosts/system/etc/hosts"
clean_target "/system/etc/hosts"
clean_target "/etc/hosts"

rm -f "$EMPTY"
exit 0
