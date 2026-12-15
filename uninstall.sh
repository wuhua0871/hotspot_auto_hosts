#!/system/bin/sh
# Hotspot Auto Hosts uninstall script (zero-residue cleanup)

PATH="/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH"
export PATH

MODDIR="${0%/*}"
TAG="# hotspot_auto_hosts"

# 1. Stop running daemon if any
if [ -f "$MODDIR/runtime/daemon.pid" ]; then
    pid="$(cat "$MODDIR/runtime/daemon.pid" 2>/dev/null)"
    if [ -n "$pid" ] && [ -d "/proc/$pid" ]; then
        kill "$pid" 2>/dev/null
    fi
fi

# 2. Clean tagged lines from external hosts modules without breaking bind mounts
clean_target() {
    target="$1"
    [ -f "$target" ] || return 0
    ( : >> "$target" ) 2>/dev/null || return 0
    grep -qF "$TAG" "$target" 2>/dev/null || return 0

    tmp="/dev/.hah_clean.$$"
    grep -vF "$TAG" "$target" 2>/dev/null > "$tmp"
    rc=$?
    if [ "$rc" -lt 2 ]; then
        if [ ! -s "$tmp" ]; then
            printf '127.0.0.1 localhost\n::1 ip6-localhost\n' > "$tmp"
        fi
        cat "$tmp" > "$target" 2>/dev/null
    fi
    rm -f "$tmp"
}

clean_target "/data/adb/modules/hosts/system/etc/hosts"
clean_target "/data/adb/modules/bindhosts/hosts"
clean_target "/system/etc/hosts"
clean_target "/etc/hosts"

exit 0
