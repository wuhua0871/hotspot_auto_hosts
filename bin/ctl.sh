#!/system/bin/sh
# Hotspot Auto Hosts core control script (shared by service.sh / WebUI / action.sh)

PATH="/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH"
export PATH

if [ -z "$MODDIR" ]; then
    SCRIPT_DIR="${0%/*}"
    case "$SCRIPT_DIR" in
        /*) ;;
        *) SCRIPT_DIR="$(pwd)/$SCRIPT_DIR" ;;
    esac
    MODDIR="${SCRIPT_DIR%/*}"
fi
[ -d "$MODDIR" ] || MODDIR="/data/adb/modules/hotspot_auto_hosts"

CONF_DIR="$MODDIR/config"
CONF_FILE="$CONF_DIR/settings.conf"
RULES_FILE="$CONF_DIR/rules.tsv"
RUNTIME_DIR="$MODDIR/runtime"
LOG_FILE="$RUNTIME_DIR/service.log"
PID_FILE="$RUNTIME_DIR/daemon.pid"
STATE_FILE="$RUNTIME_DIR/resolved.tsv"
MODE_FILE="$RUNTIME_DIR/hosts_mode"
LOCK_DIR="$RUNTIME_DIR/.hosts.lock"

TAG="# hotspot_auto_hosts"
SYSTEM_HOSTS="/system/etc/hosts"
SELF_HOSTS="$MODDIR/hosts"

mkdir -p "$CONF_DIR" "$RUNTIME_DIR"

log_msg() {
    ts="$(date '+%m-%d %H:%M:%S' 2>/dev/null || echo '00-00 00:00:00')"
    printf '[%s] %s\n' "$ts" "$1" >> "$LOG_FILE" 2>/dev/null
    lines="$(wc -l < "$LOG_FILE" 2>/dev/null || echo 0)"
    if [ "${lines:-0}" -gt 80 ] 2>/dev/null; then
        tail -n 60 "$LOG_FILE" > "${LOG_FILE}.tmp" 2>/dev/null && mv -f "${LOG_FILE}.tmp" "$LOG_FILE" 2>/dev/null
    fi
}

ensure_defaults() {
    if [ ! -f "$CONF_FILE" ]; then
        cat > "$CONF_FILE" <<'EOF'
ENABLED=1
HOTSPOT_ONLY=1
ONLY_REACHABLE_LIVE=1
POLL_INTERVAL=15
IFACE_ALLOW=
EOF
    fi
    if [ ! -f "$RULES_FILE" ]; then
        printf '0|mypc|.201||Example rule (enable or import in KsuWebUI)\n' > "$RULES_FILE"
    fi
}

load_settings() {
    ensure_defaults
    ENABLED=1
    HOTSPOT_ONLY=1
    ONLY_REACHABLE_LIVE=1
    POLL_INTERVAL=15
    IFACE_ALLOW=""

    while IFS='=' read -r k v; do
        case "$k" in
            ""|\#*) continue ;;
            ENABLED) [ "$v" = "0" ] && ENABLED=0 || ENABLED=1 ;;
            HOTSPOT_ONLY) [ "$v" = "0" ] && HOTSPOT_ONLY=0 || HOTSPOT_ONLY=1 ;;
            ONLY_REACHABLE_LIVE) [ "$v" = "0" ] && ONLY_REACHABLE_LIVE=0 || ONLY_REACHABLE_LIVE=1 ;;
            POLL_INTERVAL)
                case "$v" in
                    *[!0-9]*|"") POLL_INTERVAL=15 ;;
                    *)
                        if [ "$v" -lt 5 ]; then POLL_INTERVAL=5
                        elif [ "$v" -gt 300 ]; then POLL_INTERVAL=300
                        else POLL_INTERVAL="$v"; fi
                        ;;
                esac
                ;;
            IFACE_ALLOW) IFACE_ALLOW="$v" ;;
        esac
    done < "$CONF_FILE"
}

acquire_lock() {
    tries=0
    while ! mkdir "$LOCK_DIR" 2>/dev/null; do
        tries=$((tries + 1))
        if [ "$tries" -ge 50 ]; then
            rmdir "$LOCK_DIR" 2>/dev/null
            mkdir "$LOCK_DIR" 2>/dev/null || return 1
            break
        fi
        sleep 0.1 2>/dev/null || sleep 1
    done
    return 0
}

release_lock() {
    rmdir "$LOCK_DIR" 2>/dev/null
}

is_hosts_writable() {
    target="$1"
    [ -e "$target" ] || return 1
    ( : >> "$target" ) 2>/dev/null
}

init_hosts_target() {
    HOSTS_TARGET="$SYSTEM_HOSTS"
    HOSTS_MODE="external"

    if [ -f "$MODE_FILE" ] && [ "$(cat "$MODE_FILE" 2>/dev/null)" = "self" ] && [ -f "$SELF_HOSTS" ]; then
        if grep -q " /system/etc/hosts " /proc/mounts 2>/dev/null; then
            HOSTS_TARGET="$SELF_HOSTS"
            HOSTS_MODE="self"
            return 0
        fi
    fi

    if is_hosts_writable "$SYSTEM_HOSTS"; then
        HOSTS_TARGET="$SYSTEM_HOSTS"
        HOSTS_MODE="external"
        printf 'external\n' > "$MODE_FILE"
        return 0
    fi

    if [ -r "$SYSTEM_HOSTS" ]; then
        cat "$SYSTEM_HOSTS" > "$SELF_HOSTS" 2>/dev/null
    else
        printf '127.0.0.1 localhost\n::1 ip6-localhost\n' > "$SELF_HOSTS"
    fi

    if grep -qF "$TAG" "$SELF_HOSTS" 2>/dev/null; then
        grep -vF "$TAG" "$SELF_HOSTS" > "${SELF_HOSTS}.init" 2>/dev/null
        if [ -s "${SELF_HOSTS}.init" ]; then
            mv -f "${SELF_HOSTS}.init" "$SELF_HOSTS"
        else
            rm -f "${SELF_HOSTS}.init"
        fi
    fi

    chown 0:0 "$SELF_HOSTS" 2>/dev/null
    chmod 0644 "$SELF_HOSTS" 2>/dev/null
    chcon --reference="$SYSTEM_HOSTS" "$SELF_HOSTS" 2>/dev/null || chcon u:object_r:system_file:s0 "$SELF_HOSTS" 2>/dev/null

    if mount --bind "$SELF_HOSTS" "$SYSTEM_HOSTS" 2>/dev/null; then
        HOSTS_TARGET="$SELF_HOSTS"
        HOSTS_MODE="self"
        printf 'self\n' > "$MODE_FILE"
        log_msg "Bind-mounted isolated hosts ($SELF_HOSTS -> $SYSTEM_HOSTS)"
        return 0
    else
        HOSTS_MODE="readonly"
        printf 'readonly\n' > "$MODE_FILE"
        log_msg "ERROR: failed to mount or write $SYSTEM_HOSTS"
        return 1
    fi
}

resolve_hosts_target_now() {
    if [ -f "$MODE_FILE" ] && [ "$(cat "$MODE_FILE" 2>/dev/null)" = "self" ] && [ -f "$SELF_HOSTS" ]; then
        HOSTS_TARGET="$SELF_HOSTS"
        HOSTS_MODE="self"
        return 0
    fi
    if is_hosts_writable "$SYSTEM_HOSTS"; then
        HOSTS_TARGET="$SYSTEM_HOSTS"
        HOSTS_MODE="external"
        return 0
    fi
    init_hosts_target
}

validate_hostname() {
    h="$1"
    [ -n "$h" ] || return 1
    [ "${#h}" -le 63 ] || return 1
    case "$h" in
        *[!a-zA-Z0-9._-]*) return 1 ;;
        -*|*.) return 1 ;;
    esac
    return 0
}

normalize_suffix() {
    s="$1"
    [ -z "$s" ] && { printf ''; return 0; }
    s="${s#.}"
    case "$s" in
        *[!0-9]*|"") return 1 ;;
    esac
    while [ "${#s}" -gt 1 ]; do
        case "$s" in
            0*) s="${s#0}" ;;
            *) break ;;
        esac
    done
    if [ "$s" -lt 0 ] || [ "$s" -gt 255 ]; then
        return 1
    fi
    printf '.%s' "$s"
    return 0
}

normalize_mac() {
    m="$(printf '%s' "$1" | tr 'A-Z-' 'a-z:')"
    [ -z "$m" ] && { printf ''; return 0; }
    if printf '%s\n' "$m" | grep -Eq '^([0-9a-f]{2}:){5}[0-9a-f]{2}$'; then
        printf '%s' "$m"
        return 0
    fi
    return 1
}

sanitize_note() {
    printf '%s' "$1" | tr '|\r\n' '   ' | cut -c 1-48
}

is_iface_in_allowlist() {
    iface="$1"
    [ -z "$IFACE_ALLOW" ] && return 1
    old_ifs="$IFS"
    IFS=', '
    for item in $IFACE_ALLOW; do
        if [ -n "$item" ] && [ "$item" = "$iface" ]; then
            IFS="$old_ifs"
            return 0
        fi
    done
    IFS="$old_ifs"
    return 1
}

is_hotspot_iface() {
    iface="$1"
    [ -n "$iface" ] || return 1
    if is_iface_in_allowlist "$iface"; then
        return 0
    fi
    case "$iface" in
        ap*|swlan*|softap*|uap*|wlan1|wlan2|wlan3|rndis*|usb*|ncm*|bt-pan*|tether*)
            return 0
            ;;
    esac
    if command -v iw >/dev/null 2>&1; then
        if iw dev "$iface" info 2>/dev/null | grep -q "type AP"; then
            return 0
        fi
    fi
    return 1
}

is_iface_allowed() {
    iface="$1"
    if [ "$HOTSPOT_ONLY" = "0" ]; then
        return 0
    fi
    is_hotspot_iface "$iface"
}

is_iface_up_ipv4() {
    iface="$1"
    ip -4 addr show dev "$iface" up 2>/dev/null | grep -q "inet "
}

extract_mac_from_rest() {
    prev=""
    for tok in $1; do
        if [ "$prev" = "lladdr" ]; then
            printf '%s' "$tok" | tr 'A-Z' 'a-z'
            return 0
        fi
        prev="$tok"
    done
    printf ''
}

extract_state_from_rest() {
    last=""
    for tok in $1; do
        last="$tok"
    done
    printf '%s' "$last"
}

flush_state_to_hosts() {
    resolve_hosts_target_now || return 1
    acquire_lock || return 1

    DESIRED_TMP="$RUNTIME_DIR/.desired.$$"
    CURRENT_TMP="$RUNTIME_DIR/.current.$$"
    OUT_TMP="$RUNTIME_DIR/.hosts_out.$$"

    : > "$DESIRED_TMP"
    if [ -f "$STATE_FILE" ] && [ -f "$RULES_FILE" ]; then
        while IFS='|' read -r r_en r_host r_suf r_mac r_note; do
            [ "$r_en" = "1" ] || continue
            [ -n "$r_host" ] || continue
            matched_ip=""
            while IFS='|' read -r s_host s_ip s_iface s_mac s_ts; do
                if [ "$s_host" = "$r_host" ] && [ -n "$s_ip" ]; then
                    matched_ip="$s_ip"
                fi
            done < "$STATE_FILE"
            if [ -n "$matched_ip" ]; then
                printf '%s %s %s\n' "$matched_ip" "$r_host" "$TAG" >> "$DESIRED_TMP"
            fi
        done < "$RULES_FILE"
    fi

    grep -F "$TAG" "$HOSTS_TARGET" 2>/dev/null > "$CURRENT_TMP" || true
    if cmp -s "$DESIRED_TMP" "$CURRENT_TMP" 2>/dev/null; then
        rm -f "$DESIRED_TMP" "$CURRENT_TMP" "$OUT_TMP"
        release_lock
        return 0
    fi

    BASE_TMP="$RUNTIME_DIR/.hosts_base.$$"
    grep -vF "$TAG" "$HOSTS_TARGET" 2>/dev/null > "$BASE_TMP"
    rc=$?
    if [ "$rc" -ge 2 ]; then
        log_msg "ERROR: failed reading $HOSTS_TARGET (rc=$rc), aborted write"
        rm -f "$DESIRED_TMP" "$CURRENT_TMP" "$BASE_TMP" "$OUT_TMP"
        release_lock
        return 1
    fi

    if [ ! -s "$BASE_TMP" ]; then
        printf '127.0.0.1 localhost\n::1 ip6-localhost\n' > "$BASE_TMP"
    fi

    cat "$DESIRED_TMP" "$BASE_TMP" > "$OUT_TMP"
    rm -f "$BASE_TMP"

    if cat "$OUT_TMP" > "$HOSTS_TARGET" 2>/dev/null; then
        if [ -s "$DESIRED_TMP" ]; then
            summary="$(tr '\n' ';' < "$DESIRED_TMP" | sed 's/ # hotspot_auto_hosts//g; s/;$//')"
            log_msg "Updated hosts ($HOSTS_MODE): $summary"
        else
            log_msg "Cleared all managed entries ($HOSTS_MODE)"
        fi
    else
        log_msg "ERROR: failed writing $HOSTS_TARGET"
        rm -f "$DESIRED_TMP" "$CURRENT_TMP" "$OUT_TMP"
        release_lock
        return 1
    fi

    rm -f "$DESIRED_TMP" "$CURRENT_TMP" "$OUT_TMP"
    release_lock
    return 0
}

update_state_entry() {
    u_host="$1"
    u_ip="$2"
    u_iface="$3"
    u_mac="$4"
    ts="$(date '+%m-%d %H:%M:%S' 2>/dev/null || echo '')"

    if [ -f "$STATE_FILE" ]; then
        while IFS='|' read -r s_host s_ip s_iface s_mac s_ts; do
            if [ "$s_host" = "$u_host" ] && [ "$s_ip" = "$u_ip" ] && [ "$s_iface" = "$u_iface" ]; then
                return 1
            fi
        done < "$STATE_FILE"
    fi

    ST_TMP="$RUNTIME_DIR/.state.$$"
    if [ -f "$STATE_FILE" ]; then
        grep -v "^${u_host}|" "$STATE_FILE" 2>/dev/null > "$ST_TMP" || true
    else
        : > "$ST_TMP"
    fi
    printf '%s|%s|%s|%s|%s\n' "$u_host" "$u_ip" "$u_iface" "$u_mac" "$ts" >> "$ST_TMP"
    mv -f "$ST_TMP" "$STATE_FILE"
    return 0
}

process_neighbor_event() {
    ev_ip="$1"
    ev_iface="$2"
    ev_mac="$3"
    ev_state="$4"
    ev_mode="$5"

    case "$ev_ip" in
        *.*.*.*) ;;
        *) return 0 ;;
    esac

    case "$ev_state" in
        FAILED|INCOMPLETE|NONE|"") return 0 ;;
    esac

    if [ "$ev_mode" = "live" ] && [ "$ONLY_REACHABLE_LIVE" = "1" ]; then
        case "$ev_state" in
            REACHABLE|PERMANENT) ;;
            *) return 0 ;;
        esac
    elif [ "$ev_mode" = "scan_primary" ]; then
        case "$ev_state" in
            REACHABLE|PERMANENT) ;;
            *) return 0 ;;
        esac
    elif [ "$ev_mode" = "scan_fallback" ]; then
        case "$ev_state" in
            STALE|DELAY|PROBE) ;;
            *) return 0 ;;
        esac
        is_iface_up_ipv4 "$ev_iface" || return 0
    fi

    is_iface_allowed "$ev_iface" || return 0

    changed=0
    while IFS='|' read -r r_en r_host r_suf r_mac r_note; do
        [ "$r_en" = "1" ] || continue
        [ -n "$r_host" ] || continue
        [ -n "$r_suf" ] || [ -n "$r_mac" ] || continue

        if [ "$ev_mode" = "scan_fallback" ] && [ -f "$RUNTIME_DIR/.scan_hit" ]; then
            grep -Fxq "$r_host" "$RUNTIME_DIR/.scan_hit" 2>/dev/null && continue
        fi

        if [ -n "$r_suf" ]; then
            case "$ev_ip" in
                *"$r_suf") ;;
                *) continue ;;
            esac
        fi

        if [ -n "$r_mac" ]; then
            [ "$ev_mac" = "$r_mac" ] || continue
        fi

        if [ "$ev_mode" = "scan_primary" ]; then
            printf '%s\n' "$r_host" >> "$RUNTIME_DIR/.scan_hit"
        fi

        if update_state_entry "$r_host" "$ev_ip" "$ev_iface" "$ev_mac"; then
            changed=1
        fi
    done < "$RULES_FILE"

    if [ "$changed" = "1" ] || [ "$ev_mode" = "live" ]; then
        flush_state_to_hosts
    fi
}

scan_neighbors() {
    load_settings
    if [ "$ENABLED" != "1" ]; then
        return 0
    fi

    NEIGH_TMP="$RUNTIME_DIR/.neigh.$$"
    ip -4 neigh show 2>/dev/null > "$NEIGH_TMP"
    : > "$RUNTIME_DIR/.scan_hit"

    while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        mac="$(extract_mac_from_rest "$rest")"
        state="$(extract_state_from_rest "$rest")"
        process_neighbor_event "$ip" "$iface" "$mac" "$state" "scan_primary"
    done < "$NEIGH_TMP"

    while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        mac="$(extract_mac_from_rest "$rest")"
        state="$(extract_state_from_rest "$rest")"
        process_neighbor_event "$ip" "$iface" "$mac" "$state" "scan_fallback"
    done < "$NEIGH_TMP"

    rm -f "$NEIGH_TMP" "$RUNTIME_DIR/.scan_hit"
    flush_state_to_hosts
}

clean_hosts_entries() {
    : > "$STATE_FILE"
    flush_state_to_hosts
}

is_daemon_running() {
    if [ -f "$PID_FILE" ]; then
        pid="$(cat "$PID_FILE" 2>/dev/null)"
        if [ -n "$pid" ] && [ -d "/proc/$pid" ]; then
            if grep -q "service.sh" "/proc/$pid/cmdline" 2>/dev/null; then
                printf '%s' "$pid"
                return 0
            fi
        fi
    fi
    return 1
}

stop_daemon() {
    if pid="$(is_daemon_running)"; then
        kill "$pid" 2>/dev/null
        for p in /proc/[0-9]*; do
            [ -r "$p/status" ] || continue
            ppid=""
            while read -r k v _; do
                if [ "$k" = "PPid:" ]; then
                    ppid="$v"
                    break
                fi
            done < "$p/status"
            if [ "$ppid" = "$pid" ]; then
                kill "${p#/proc/}" 2>/dev/null
            fi
        done
        sleep 0.3 2>/dev/null || sleep 1
        rm -f "$PID_FILE"
    fi
}

restart_daemon() {
    stop_daemon
    (/system/bin/sh "$MODDIR/service.sh" --reload </dev/null >/dev/null 2>&1 &)
    sleep 0.5 2>/dev/null || sleep 1
    log_msg "Triggered daemon reload"
}

cmd_status() {
    load_settings
    resolve_hosts_target_now >/dev/null 2>&1
    pid="$(is_daemon_running 2>/dev/null || echo '')"
    if [ -n "$pid" ]; then
        running=1
    else
        running=0
    fi
    managed_count="$(grep -cF "$TAG" "$HOSTS_TARGET" 2>/dev/null || echo 0)"
    printf 'RUNNING=%s\n' "$running"
    printf 'PID=%s\n' "$pid"
    printf 'HOSTS_MODE=%s\n' "$HOSTS_MODE"
    printf 'HOSTS_TARGET=%s\n' "$HOSTS_TARGET"
    printf 'MANAGED_COUNT=%s\n' "$managed_count"
    printf 'ENABLED=%s\n' "$ENABLED"
    printf 'HOTSPOT_ONLY=%s\n' "$HOTSPOT_ONLY"
    printf 'ONLY_REACHABLE_LIVE=%s\n' "$ONLY_REACHABLE_LIVE"
    printf 'POLL_INTERVAL=%s\n' "$POLL_INTERVAL"
    printf 'IFACE_ALLOW=%s\n' "$IFACE_ALLOW"
}

cmd_list_rules() {
    ensure_defaults
    cat "$RULES_FILE"
}

cmd_save_rule() {
    old_host="$1"
    r_en="$2"
    r_host="$3"
    r_suf_raw="$4"
    r_mac_raw="$5"
    r_note_raw="$6"

    [ "$r_en" = "0" ] || r_en="1"
    validate_hostname "$r_host" || { echo "ERR:Invalid hostname (letters/digits/._- only)"; return 1; }
    r_suf="$(normalize_suffix "$r_suf_raw")" || { echo "ERR:Invalid IP suffix (0-255, e.g. .201)"; return 1; }
    r_mac="$(normalize_mac "$r_mac_raw")" || { echo "ERR:Invalid MAC address (e.g. aa:bb:cc:dd:ee:ff)"; return 1; }
    if [ -z "$r_suf" ] && [ -z "$r_mac" ]; then
        echo "ERR:Please provide at least an IP suffix or a MAC address"
        return 1
    fi
    r_note="$(sanitize_note "$r_note_raw")"

    ensure_defaults
    RTMP="$RUNTIME_DIR/.rules.$$"
    : > "$RTMP"
    replaced=0
    while IFS='|' read -r e h s m n; do
        [ -n "$h" ] || continue
        if [ -n "$old_host" ] && [ "$h" = "$old_host" ]; then
            printf '%s|%s|%s|%s|%s\n' "$r_en" "$r_host" "$r_suf" "$r_mac" "$r_note" >> "$RTMP"
            replaced=1
        elif [ "$h" = "$r_host" ]; then
            if [ "$replaced" = "0" ]; then
                printf '%s|%s|%s|%s|%s\n' "$r_en" "$r_host" "$r_suf" "$r_mac" "$r_note" >> "$RTMP"
                replaced=1
            fi
        else
            printf '%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" >> "$RTMP"
        fi
    done < "$RULES_FILE"

    if [ "$replaced" = "0" ]; then
        printf '%s|%s|%s|%s|%s\n' "$r_en" "$r_host" "$r_suf" "$r_mac" "$r_note" >> "$RTMP"
    fi
    mv -f "$RTMP" "$RULES_FILE"

    if [ -f "$STATE_FILE" ]; then
        grep -v "^${r_host}|" "$STATE_FILE" 2>/dev/null | grep -v "^${old_host:-__NONE__}|" > "$RUNTIME_DIR/.st_clean.$$" || true
        mv -f "$RUNTIME_DIR/.st_clean.$$" "$STATE_FILE"
    fi

    log_msg "Saved rule: $r_host (suffix=$r_suf mac=$r_mac enabled=$r_en)"
    scan_neighbors
    echo "OK"
}

cmd_delete_rule() {
    del_host="$1"
    validate_hostname "$del_host" || { echo "ERR:Invalid hostname"; return 1; }
    ensure_defaults
    RTMP="$RUNTIME_DIR/.rules.$$"
    : > "$RTMP"
    while IFS='|' read -r e h s m n; do
        [ -n "$h" ] || continue
        [ "$h" = "$del_host" ] && continue
        printf '%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" >> "$RTMP"
    done < "$RULES_FILE"
    mv -f "$RTMP" "$RULES_FILE"

    if [ -f "$STATE_FILE" ]; then
        grep -v "^${del_host}|" "$STATE_FILE" 2>/dev/null > "$RUNTIME_DIR/.st_clean.$$" || true
        mv -f "$RUNTIME_DIR/.st_clean.$$" "$STATE_FILE"
    fi
    log_msg "Deleted rule: $del_host"
    flush_state_to_hosts
    echo "OK"
}

cmd_toggle_rule() {
    t_host="$1"
    t_en="$2"
    [ "$t_en" = "0" ] || t_en="1"
    validate_hostname "$t_host" || { echo "ERR:Invalid hostname"; return 1; }
    ensure_defaults
    RTMP="$RUNTIME_DIR/.rules.$$"
    : > "$RTMP"
    while IFS='|' read -r e h s m n; do
        [ -n "$h" ] || continue
        if [ "$h" = "$t_host" ]; then
            printf '%s|%s|%s|%s|%s\n' "$t_en" "$h" "$s" "$m" "$n" >> "$RTMP"
        else
            printf '%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" >> "$RTMP"
        fi
    done < "$RULES_FILE"
    mv -f "$RTMP" "$RULES_FILE"
    log_msg "Toggled rule: $t_host -> $t_en"
    if [ "$t_en" = "1" ]; then
        scan_neighbors
    else
        flush_state_to_hosts
    fi
    echo "OK"
}

cmd_save_settings() {
    s_en="$1"
    s_hot="$2"
    s_reach="$3"
    s_poll="$4"
    s_allow="$5"

    [ "$s_en" = "0" ] || s_en="1"
    [ "$s_hot" = "0" ] || s_hot="1"
    [ "$s_reach" = "0" ] || s_reach="1"
    case "$s_poll" in
        *[!0-9]*|"") s_poll=15 ;;
        *)
            [ "$s_poll" -lt 5 ] && s_poll=5
            [ "$s_poll" -gt 300 ] && s_poll=300
            ;;
    esac
    s_allow="$(printf '%s' "$s_allow" | tr -cd 'a-zA-Z0-9._,- ')"

    cat > "$CONF_FILE" <<EOF
ENABLED=$s_en
HOTSPOT_ONLY=$s_hot
ONLY_REACHABLE_LIVE=$s_reach
POLL_INTERVAL=$s_poll
IFACE_ALLOW=$s_allow
EOF
    log_msg "Settings saved: ENABLED=$s_en HOTSPOT_ONLY=$s_hot REACHABLE_LIVE=$s_reach POLL=${s_poll}s"
    if [ "$s_en" = "1" ]; then
        scan_neighbors
    fi
    restart_daemon
    echo "OK"
}

cmd_list_neighbors() {
    load_settings
    ip -4 neigh show 2>/dev/null | while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        case "$ip" in *.*.*.*) ;; *) continue ;; esac
        mac="$(extract_mac_from_rest "$rest")"
        state="$(extract_state_from_rest "$rest")"
        case "$state" in FAILED|NONE|"") continue ;; esac
        if is_hotspot_iface "$iface"; then
            ishot=1
        else
            ishot=0
        fi
        printf '%s|%s|%s|%s|%s\n' "$ip" "$iface" "$mac" "$state" "$ishot"
    done
}

cmd_list_managed() {
    resolve_hosts_target_now >/dev/null 2>&1 || return 0
    grep -F "$TAG" "$HOSTS_TARGET" 2>/dev/null | while read -r ip host rest; do
        iface=""
        mac=""
        ts=""
        if [ -f "$STATE_FILE" ]; then
            while IFS='|' read -r s_host s_ip s_iface s_mac s_ts; do
                if [ "$s_host" = "$host" ]; then
                    iface="$s_iface"
                    mac="$s_mac"
                    ts="$s_ts"
                fi
            done < "$STATE_FILE"
        fi
        printf '%s|%s|%s|%s|%s\n' "$host" "$ip" "$iface" "$mac" "$ts"
    done
}

case "$1" in
    __source_only__) ;;
    init) init_hosts_target ;;
    status) cmd_status ;;
    list-rules) cmd_list_rules ;;
    save-rule) shift; cmd_save_rule "$@" ;;
    delete-rule) shift; cmd_delete_rule "$@" ;;
    toggle-rule) shift; cmd_toggle_rule "$@" ;;
    save-settings) shift; cmd_save_settings "$@" ;;
    list-neighbors) cmd_list_neighbors ;;
    list-managed) cmd_list_managed ;;
    sync) scan_neighbors && echo "OK" ;;
    clean) clean_hosts_entries && echo "OK" ;;
    restart) restart_daemon && echo "OK" ;;
    stop) stop_daemon && echo "OK" ;;
    logs) [ -f "$LOG_FILE" ] && cat "$LOG_FILE" ;;
    clear-logs) : > "$LOG_FILE" && echo "OK" ;;
    *)
        echo "Usage: ctl.sh {init|status|list-rules|save-rule|delete-rule|toggle-rule|save-settings|list-neighbors|list-managed|sync|clean|restart|stop|logs|clear-logs}"
        exit 1
        ;;
esac
