#!/system/bin/sh
# Hotspot Auto Hosts core control script (shared by service.sh / WebUI / action.sh / uninstall.sh)
#
# Data formats
#   config/rules.tsv      enabled|hostname|ip_suffix|mac|note|scope
#                         scope = inherit | hotspot | all | iface:<if1>[,<if2>...]
#                         (v2.0.0 5-column rows are migrated automatically)
#   runtime/resolved.tsv  hostname|ip|iface|mac|time|status|netfp|gwmac
#                         status = active (written to hosts) | stale (network left, remembered)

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
LOCK_DIR="$RUNTIME_DIR/.lock"
PROBE_STAMP="$RUNTIME_DIR/.last_probe"
NETCHK_STAMP="$RUNTIME_DIR/.last_netchk"

TAG="# hotspot_auto_hosts"
# A managed line is exactly: "<IPv4> <hostname> # hotspot_auto_hosts"
MANAGED_RE='^([0-9]{1,3}\.){3}[0-9]{1,3} [A-Za-z0-9._-]+ # hotspot_auto_hosts$'
SYSTEM_HOSTS="/system/etc/hosts"
SELF_HOSTS="$MODDIR/hosts"

LOCK_HELD=0
LOCK_DEPTH=0
CHANGED=0
W_CHANGED=0

mkdir -p "$CONF_DIR" "$RUNTIME_DIR" 2>/dev/null

# ---------------------------------------------------------------- utilities

log_msg() {
    lm_ts="$(date '+%m-%d %H:%M:%S' 2>/dev/null || echo '00-00 00:00:00')"
    printf '[%s] %s\n' "$lm_ts" "$1" >> "$LOG_FILE" 2>/dev/null
    lm_lines="$(wc -l < "$LOG_FILE" 2>/dev/null || echo 0)"
    if [ "${lm_lines:-0}" -gt 120 ] 2>/dev/null; then
        tail -n 80 "$LOG_FILE" > "${LOG_FILE}.tmp" 2>/dev/null && mv -f "${LOG_FILE}.tmp" "$LOG_FILE" 2>/dev/null
    fi
}

now_epoch() {
    date '+%s' 2>/dev/null || echo 0
}

now_display() {
    date '+%m-%d %H:%M:%S' 2>/dev/null || echo ''
}

is_ipv4() {
    case "$1" in
        ""|*[!0-9.]*|.*|*.|*..*) return 1 ;;
    esac
    ii_old="$IFS"
    IFS='.'
    set -- $1
    IFS="$ii_old"
    [ "$#" -eq 4 ] || return 1
    for ii_oct in "$@"; do
        [ "${#ii_oct}" -le 3 ] || return 1
        [ "$ii_oct" -le 255 ] 2>/dev/null || return 1
    done
    return 0
}

validate_iface() {
    case "$1" in
        ""|*[!A-Za-z0-9._-]*) return 1 ;;
    esac
    [ "${#1}" -le 15 ]
}

# "wlan0, eth0 ,wlan0" -> "wlan0,eth0"; fails on any invalid name
normalize_iface_list() {
    nil_out=""
    nil_old="$IFS"
    set -f
    IFS=', 	'
    for nil_it in $1; do
        [ -n "$nil_it" ] || continue
        if ! validate_iface "$nil_it"; then
            IFS="$nil_old"
            set +f
            NIL_BAD="$nil_it"
            return 1
        fi
        case ",$nil_out," in
            *",$nil_it,"*) ;;
            *) nil_out="${nil_out:+$nil_out,}$nil_it" ;;
        esac
    done
    IFS="$nil_old"
    set +f
    printf '%s' "$nil_out"
    return 0
}

iface_in_list() {
    iil_if="$1"
    [ -n "$iil_if" ] && [ -n "$2" ] || return 1
    case ",$(printf '%s' "$2" | tr -d ' \t')," in
        *",$iil_if,"*) return 0 ;;
    esac
    return 1
}

file_sig() {
    if command -v md5sum >/dev/null 2>&1; then
        md5sum < "$1" 2>/dev/null | cut -d' ' -f1
    elif command -v cksum >/dev/null 2>&1; then
        cksum < "$1" 2>/dev/null
    else
        wc -c < "$1" 2>/dev/null
    fi
}

file_id() {
    stat -L -c '%d:%i' "$1" 2>/dev/null || stat -c '%d:%i' "$1" 2>/dev/null
}

# ------------------------------------------------------------ configuration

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
        printf '0|mypc|.201||Example rule (enable or import in KsuWebUI)|inherit\n' > "$RULES_FILE"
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
            IFACE_ALLOW)
                IFACE_ALLOW="$(normalize_iface_list "$v" 2>/dev/null)" || IFACE_ALLOW=""
                ;;
        esac
    done < "$CONF_FILE"
}

# Interface names recognised as hotspot/tethering purely by name (no runtime probing)
is_hotspot_name() {
    case "$1" in
        ap*|swlan*|softap*|uap*|wlan1|wlan2|wlan3|rndis*|usb*|ncm*|bt-pan*|tether*) return 0 ;;
    esac
    return 1
}

# Pick an interface name out of a free-text note ("从 wlan0 导入", "Imported from ap0", ...)
guess_iface_from_note() {
    for gi_tok in $(printf '%s' "$1" | sed 's/[^A-Za-z0-9_.-]/ /g'); do
        case "$gi_tok" in
            wlan*|ap*|swlan*|softap*|uap*|rndis*|usb*|ncm*|bt-pan*|tether*|eth*)
                if validate_iface "$gi_tok"; then
                    printf '%s' "$gi_tok"
                    return 0
                fi
                ;;
        esac
    done
    return 1
}

# Upgrade v2.0.0 rules (5 columns) to v2.1 (6 columns, explicit scope) without changing behaviour,
# except that rules imported from a non-hotspot interface (e.g. a NAS on home Wi-Fi wlan0) that the
# old global guard silently blocked now get their own interface scope so they actually work.
migrate_rules() {
    [ -f "$RULES_FILE" ] || return 0
    mr_need=0
    while IFS='|' read -r e h s m n sc; do
        [ -n "$h" ] || continue
        [ -z "$sc" ] && mr_need=1
    done < "$RULES_FILE"
    [ "$mr_need" = "1" ] || return 0

    load_settings
    [ -f "$RULES_FILE.v200.bak" ] || cp -f "$RULES_FILE" "$RULES_FILE.v200.bak" 2>/dev/null
    mr_tmp="$CONF_DIR/.rules.migrate.$$"
    : > "$mr_tmp" || return 1
    while IFS='|' read -r e h s m n sc; do
        [ -n "$h" ] || continue
        e="$(printf '%s' "$e" | tr -d '\r ')"
        n="$(printf '%s' "$n" | tr -d '\r')"
        sc="$(printf '%s' "$sc" | tr -d '\r ')"
        if [ -z "$sc" ]; then
            sc="inherit"
            if mr_if="$(guess_iface_from_note "$n")"; then
                if [ "$HOTSPOT_ONLY" = "1" ] && ! is_hotspot_name "$mr_if" && ! iface_in_list "$mr_if" "$IFACE_ALLOW"; then
                    sc="iface:$mr_if"
                fi
            fi
            printf 'MIGRATED:%s:%s\n' "$h" "$sc"
            log_msg "Migrated rule $h -> scope=$sc"
        fi
        printf '%s|%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" "$sc" >> "$mr_tmp"
    done < "$RULES_FILE"
    if [ -s "$mr_tmp" ]; then
        mv -f "$mr_tmp" "$RULES_FILE"
    else
        rm -f "$mr_tmp"
    fi
    return 0
}

# ----------------------------------------------------------------- locking

acquire_lock() {
    if [ "$LOCK_HELD" = "1" ]; then
        LOCK_DEPTH=$((LOCK_DEPTH + 1))
        return 0
    fi
    al_tries=0
    while ! mkdir "$LOCK_DIR" 2>/dev/null; do
        al_tries=$((al_tries + 1))
        al_owner=""
        al_since=""
        if [ -f "$LOCK_DIR/owner" ]; then
            read -r al_owner al_since < "$LOCK_DIR/owner" 2>/dev/null
        fi
        al_stale=0
        if [ -n "$al_owner" ] && ! kill -0 "$al_owner" 2>/dev/null; then
            al_stale=1
        elif [ -z "$al_owner" ] && [ "$al_tries" -ge 30 ]; then
            al_stale=1
        elif [ -n "$al_since" ]; then
            al_now="$(now_epoch)"
            [ $((al_now - al_since)) -gt 120 ] 2>/dev/null && al_stale=1
        fi
        if [ "$al_stale" = "1" ]; then
            rm -f "$LOCK_DIR/owner" 2>/dev/null
            rmdir "$LOCK_DIR" 2>/dev/null
        fi
        [ "$al_tries" -ge 150 ] && return 1
        sleep 0.1 2>/dev/null || sleep 1
    done
    printf '%s %s\n' "$$" "$(now_epoch)" > "$LOCK_DIR/owner" 2>/dev/null
    LOCK_HELD=1
    LOCK_DEPTH=1
    return 0
}

release_lock() {
    [ "$LOCK_HELD" = "1" ] || return 0
    LOCK_DEPTH=$((LOCK_DEPTH - 1))
    [ "$LOCK_DEPTH" -gt 0 ] && return 0
    rm -f "$LOCK_DIR/owner" 2>/dev/null
    rmdir "$LOCK_DIR" 2>/dev/null
    LOCK_HELD=0
    LOCK_DEPTH=0
}

# ------------------------------------------------------------ hosts target

is_hosts_writable() {
    [ -e "$1" ] || return 1
    ( : >> "$1" ) 2>/dev/null
}

self_mount_active() {
    [ -f "$SELF_HOSTS" ] || return 1
    sma_a="$(file_id "$SYSTEM_HOSTS")"
    sma_b="$(file_id "$SELF_HOSTS")"
    if [ -n "$sma_a" ] && [ -n "$sma_b" ]; then
        [ "$sma_a" = "$sma_b" ]
        return $?
    fi
    grep -q " /system/etc/hosts " /proc/mounts 2>/dev/null
}

# Daemon-side (global mount namespace) detection; verifies the bind mount by device:inode.
init_hosts_target() {
    iht_prev="$(cat "$MODE_FILE" 2>/dev/null)"
    if [ "$iht_prev" = "self" ] && self_mount_active; then
        HOSTS_TARGET="$SELF_HOSTS"
        HOSTS_MODE="self"
        return 0
    fi

    if is_hosts_writable "$SYSTEM_HOSTS"; then
        HOSTS_TARGET="$SYSTEM_HOSTS"
        HOSTS_MODE="external"
        printf 'external\n' > "$MODE_FILE"
        [ "$iht_prev" = "self" ] && log_msg "Own bind mount no longer active; writing through $SYSTEM_HOSTS"
        return 0
    fi

    iht_tmp="$SELF_HOSTS.init.$$"
    if [ -r "$SYSTEM_HOSTS" ]; then
        grep -vE "$MANAGED_RE" "$SYSTEM_HOSTS" > "$iht_tmp" 2>/dev/null
        if [ "$?" -ge 2 ]; then
            rm -f "$iht_tmp"
            HOSTS_MODE="readonly"
            printf 'readonly\n' > "$MODE_FILE"
            log_msg "ERROR: cannot read $SYSTEM_HOSTS"
            return 1
        fi
    else
        printf '127.0.0.1 localhost\n::1 ip6-localhost\n' > "$iht_tmp"
    fi
    mv -f "$iht_tmp" "$SELF_HOSTS"

    chown 0:0 "$SELF_HOSTS" 2>/dev/null
    chmod 0644 "$SELF_HOSTS" 2>/dev/null
    chcon --reference="$SYSTEM_HOSTS" "$SELF_HOSTS" 2>/dev/null || chcon u:object_r:system_file:s0 "$SELF_HOSTS" 2>/dev/null

    if mount --bind "$SELF_HOSTS" "$SYSTEM_HOSTS" 2>/dev/null; then
        HOSTS_TARGET="$SELF_HOSTS"
        HOSTS_MODE="self"
        printf 'self\n' > "$MODE_FILE"
        log_msg "Bind-mounted isolated hosts ($SELF_HOSTS -> $SYSTEM_HOSTS)"
        return 0
    fi
    HOSTS_MODE="readonly"
    printf 'readonly\n' > "$MODE_FILE"
    log_msg "ERROR: failed to mount or write $SYSTEM_HOSTS"
    return 1
}

# Used by every writer. WebUI/su shells may live in another mount namespace, so only the daemon
# re-verifies the bind mount; other callers write the module's own copy (same inode as the mount).
resolve_hosts_target_now() {
    rht_mode="$(cat "$MODE_FILE" 2>/dev/null)"
    if [ "$rht_mode" = "self" ] && [ -f "$SELF_HOSTS" ]; then
        if [ "$HAH_DAEMON" = "1" ] && ! self_mount_active; then
            init_hosts_target
            return $?
        fi
        HOSTS_TARGET="$SELF_HOSTS"
        HOSTS_MODE="self"
        return 0
    fi
    if is_hosts_writable "$SYSTEM_HOSTS"; then
        HOSTS_TARGET="$SYSTEM_HOSTS"
        HOSTS_MODE="external"
        return 0
    fi
    if [ "$HAH_DAEMON" = "1" ]; then
        init_hosts_target
        return $?
    fi
    HOSTS_TARGET="$SYSTEM_HOSTS"
    HOSTS_MODE="readonly"
    return 1
}

# Replace the managed block of $1 with the lines in file $2 (may be empty), keeping everything else
# byte-for-byte. Writes in place (keeps inode for bind mounts), verifies, and rolls back on failure.
write_managed_block() {
    wm_target="$1"
    wm_desired="$2"
    W_CHANGED=0
    wm_cur="$RUNTIME_DIR/.wm_cur.$$"
    wm_base="$RUNTIME_DIR/.wm_base.$$"
    wm_out="$RUNTIME_DIR/.wm_out.$$"
    wm_bak="$RUNTIME_DIR/.wm_bak.$$"
    wm_try=0

    [ -f "$wm_target" ] || { log_msg "ERROR: hosts target missing: $wm_target"; return 1; }

    while :; do
        wm_try=$((wm_try + 1))
        wm_sig="$(file_sig "$wm_target")"

        grep -E "$MANAGED_RE" "$wm_target" > "$wm_cur" 2>/dev/null
        if [ "$?" -ge 2 ]; then
            log_msg "ERROR: failed reading $wm_target, aborted write"
            rm -f "$wm_cur"
            return 1
        fi
        if cmp -s "$wm_desired" "$wm_cur"; then
            rm -f "$wm_cur"
            return 0
        fi

        grep -vE "$MANAGED_RE" "$wm_target" > "$wm_base" 2>/dev/null
        if [ "$?" -ge 2 ]; then
            log_msg "ERROR: failed reading $wm_target, aborted write"
            rm -f "$wm_cur" "$wm_base"
            return 1
        fi

        wm_total="$(wc -l < "$wm_target" 2>/dev/null | tr -d ' ')"
        wm_nb="$(wc -l < "$wm_base" 2>/dev/null | tr -d ' ')"
        wm_nc="$(wc -l < "$wm_cur" 2>/dev/null | tr -d ' ')"
        wm_sum=$((wm_nb + wm_nc))
        if [ "$wm_sum" -ne "$wm_total" ] && [ "$wm_sum" -ne $((wm_total + 1)) ]; then
            log_msg "ERROR: inconsistent read of $wm_target ($wm_nb+$wm_nc vs $wm_total lines), aborted write"
            rm -f "$wm_cur" "$wm_base"
            return 1
        fi

        if ! cat "$wm_desired" "$wm_base" > "$wm_out" 2>/dev/null || ! cat "$wm_target" > "$wm_bak" 2>/dev/null; then
            log_msg "ERROR: no space for temporary hosts copy, aborted write"
            rm -f "$wm_cur" "$wm_base" "$wm_out" "$wm_bak"
            return 1
        fi

        if [ "$(file_sig "$wm_target")" = "$wm_sig" ] && [ "$(file_sig "$wm_bak")" = "$wm_sig" ]; then
            break
        fi
        rm -f "$wm_cur" "$wm_base" "$wm_out" "$wm_bak"
        if [ "$wm_try" -ge 3 ]; then
            log_msg "ERROR: $wm_target keeps changing (another tool is writing), will retry later"
            return 1
        fi
        sleep 1
    done

    if cat "$wm_out" > "$wm_target" 2>/dev/null && cmp -s "$wm_out" "$wm_target"; then
        rm -f "$wm_cur" "$wm_base" "$wm_out" "$wm_bak"
        W_CHANGED=1
        return 0
    fi

    cat "$wm_bak" > "$wm_target" 2>/dev/null
    if cmp -s "$wm_bak" "$wm_target"; then
        log_msg "ERROR: failed writing $wm_target; original content restored"
        rm -f "$wm_bak"
    else
        cp -f "$wm_bak" "$RUNTIME_DIR/hosts.rescue" 2>/dev/null
        log_msg "CRITICAL: failed writing $wm_target and rollback failed; original saved to $RUNTIME_DIR/hosts.rescue"
        rm -f "$wm_bak"
    fi
    rm -f "$wm_cur" "$wm_base" "$wm_out"
    return 1
}

# ------------------------------------------------------------------- rules

# Find a rule by exact hostname. Sets R_EN R_SUF R_MAC R_NOTE R_SCOPE.
rule_get() {
    R_EN=""; R_SUF=""; R_MAC=""; R_NOTE=""; R_SCOPE=""
    [ -f "$RULES_FILE" ] || return 1
    while IFS='|' read -r e h s m n sc; do
        if [ "$h" = "$1" ]; then
            R_EN="$e"; R_SUF="$s"; R_MAC="$m"; R_NOTE="$n"; R_SCOPE="${sc:-inherit}"
            return 0
        fi
    done < "$RULES_FILE"
    return 1
}

normalize_scope() {
    case "$1" in
        ""|inherit) printf 'inherit' ;;
        hotspot|all) printf '%s' "$1" ;;
        iface:*)
            ns_list="$(normalize_iface_list "${1#iface:}")" || return 1
            [ -n "$ns_list" ] || return 1
            printf 'iface:%s' "$ns_list"
            ;;
        *) return 1 ;;
    esac
    return 0
}

validate_hostname() {
    h="$1"
    [ -n "$h" ] || return 1
    [ "${#h}" -le 63 ] || return 1
    case "$h" in
        *[!a-zA-Z0-9._-]*) return 1 ;;
        -*|.*|*.) return 1 ;;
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

# -------------------------------------------------------------- interfaces

iface_has_default_route() {
    ip -4 route show table all 2>/dev/null | while read -r d v g dv i rest; do
        if [ "$d" = "default" ] && [ "$v" = "via" ] && [ "$dv" = "dev" ] && [ "$i" = "$1" ]; then
            echo yes
            break
        fi
    done | grep -q yes
}

iw_iface_type() {
    command -v iw >/dev/null 2>&1 || return 1
    iw dev "$1" info 2>/dev/null | while read -r a b rest; do
        if [ "$a" = "type" ]; then
            printf '%s' "$b"
            break
        fi
    done
}

is_hotspot_iface() {
    hi_if="$1"
    [ -n "$hi_if" ] || return 1
    iface_in_list "$hi_if" "$IFACE_ALLOW" && return 0
    hi_type="$(iw_iface_type "$hi_if")"
    case "$hi_type" in
        AP|"P2P-GO") return 0 ;;
        managed|"P2P-client") return 1 ;;
    esac
    case "$hi_if" in
        ap*|swlan*|softap*|uap*|rndis*|usb*|ncm*|bt-pan*|tether*)
            return 0
            ;;
        wlan1|wlan2|wlan3)
            # Some devices use these names for a second station (client) link: a default route
            # through the interface means it is an upstream Wi-Fi, not a hotspot.
            iface_has_default_route "$hi_if" && return 1
            return 0
            ;;
    esac
    return 1
}

is_iface_allowed() {
    [ "$HOTSPOT_ONLY" = "0" ] && return 0
    is_hotspot_iface "$1"
}

rule_allows_iface() {
    case "$1" in
        ""|inherit) is_iface_allowed "$2" ;;
        hotspot) is_hotspot_iface "$2" ;;
        all) return 0 ;;
        iface:*) iface_in_list "$2" "${1#iface:}" ;;
        *) is_iface_allowed "$2" ;;
    esac
}

is_iface_up_ipv4() {
    ip -4 addr show dev "$1" up 2>/dev/null | grep -q "inet "
}

# Network fingerprint of an interface. Sets NI_ADDR (own addr/prefix), NI_GW, NI_GWMAC.
netinfo() {
    NI_ADDR=""
    NI_GW=""
    NI_GWMAC=""
    NI_ADDR="$(ip -4 addr show dev "$1" 2>/dev/null | while read -r a b rest; do
        if [ "$a" = "inet" ]; then printf '%s' "$b"; break; fi
    done)"
    [ -n "$NI_ADDR" ] || return 0
    NI_GW="$(ip -4 route show table all 2>/dev/null | while read -r d v g dv i rest; do
        if [ "$d" = "default" ] && [ "$v" = "via" ] && [ "$dv" = "dev" ] && [ "$i" = "$1" ]; then
            printf '%s' "$g"; break
        fi
    done)"
    if [ -n "$NI_GW" ]; then
        NI_GWMAC="$(extract_mac_from_rest "$(ip -4 neigh show "$NI_GW" dev "$1" 2>/dev/null)")"
    fi
    return 0
}

net_matches() {
    [ -n "$NI_ADDR" ] || return 1
    [ "$1" = "$NI_ADDR@$NI_GW" ] || return 1
    if [ -n "$2" ] && [ -n "$NI_GWMAC" ] && [ "$2" != "$NI_GWMAC" ]; then
        return 1
    fi
    return 0
}

extract_mac_from_rest() {
    em_prev=""
    for em_tok in $1; do
        if [ "$em_prev" = "lladdr" ]; then
            printf '%s' "$em_tok" | tr 'A-Z' 'a-z'
            return 0
        fi
        em_prev="$em_tok"
    done
    printf ''
}

extract_state_from_rest() {
    es_last=""
    for es_tok in $1; do
        es_last="$es_tok"
    done
    printf '%s' "$es_last"
}

# ------------------------------------------------------------------- state

# Sets G_IP G_IFACE G_MAC G_TS G_ST G_FP G_GWM for an exact hostname.
state_get() {
    G_IP=""; G_IFACE=""; G_MAC=""; G_TS=""; G_ST=""; G_FP=""; G_GWM=""
    [ -f "$STATE_FILE" ] || return 1
    while IFS='|' read -r s_h s_ip s_if s_mac s_ts s_st s_fp s_gwm; do
        if [ "$s_h" = "$1" ]; then
            G_IP="$s_ip"; G_IFACE="$s_if"; G_MAC="$s_mac"; G_TS="$s_ts"
            G_ST="${s_st:-active}"; G_FP="$s_fp"; G_GWM="$s_gwm"
            return 0
        fi
    done < "$STATE_FILE"
    return 1
}

# Remove all state rows of the given exact hostnames (any number of args)
state_del_hosts() {
    [ -f "$STATE_FILE" ] || return 0
    sd_tmp="$RUNTIME_DIR/.state_del.$$"
    : > "$sd_tmp"
    sd_hit=0
    while IFS= read -r sd_line; do
        sd_h="${sd_line%%|*}"
        sd_drop=0
        for sd_x in "$@"; do
            [ -n "$sd_x" ] && [ "$sd_h" = "$sd_x" ] && sd_drop=1
        done
        if [ "$sd_drop" = "1" ]; then
            sd_hit=1
        else
            printf '%s\n' "$sd_line" >> "$sd_tmp"
        fi
    done < "$STATE_FILE"
    if [ "$sd_hit" = "1" ]; then
        mv -f "$sd_tmp" "$STATE_FILE"
        CHANGED=1
    else
        rm -f "$sd_tmp"
    fi
}

state_put() {
    sp_host="${1%%|*}"
    sp_tmp="$RUNTIME_DIR/.state_put.$$"
    : > "$sp_tmp"
    if [ -f "$STATE_FILE" ]; then
        while IFS= read -r sp_line; do
            [ "${sp_line%%|*}" = "$sp_host" ] && continue
            [ -n "$sp_line" ] && printf '%s\n' "$sp_line" >> "$sp_tmp"
        done < "$STATE_FILE"
    fi
    printf '%s\n' "$1" >> "$sp_tmp"
    mv -f "$sp_tmp" "$STATE_FILE"
}

update_state_entry() {
    u_host="$1"; u_ip="$2"; u_if="$3"; u_mac="$4"
    if state_get "$u_host" && [ "$G_ST" = "active" ] && [ "$G_IP" = "$u_ip" ] && [ "$G_IFACE" = "$u_if" ] && [ "$G_MAC" = "$u_mac" ]; then
        return 1
    fi
    netinfo "$u_if"
    state_put "$u_host|$u_ip|$u_if|$u_mac|$(now_display)|active|$NI_ADDR@$NI_GW|$NI_GWMAC"
    log_msg "Matched $u_host -> $u_ip ($u_if)"
    CHANGED=1
    return 0
}

# Same interface + same IP now answered by a different MAC: the old mapping points to a wrong device.
state_revoke_conflicts() {
    [ -n "$3" ] && [ -f "$STATE_FILE" ] || return 0
    rc_tmp="$RUNTIME_DIR/.state_rc.$$"
    : > "$rc_tmp"
    rc_hit=0
    while IFS='|' read -r s_h s_ip s_if s_mac s_rest; do
        [ -n "$s_h" ] || continue
        if [ "$s_ip" = "$1" ] && [ "$s_if" = "$2" ] && [ -n "$s_mac" ] && [ "$s_mac" != "$3" ]; then
            rc_hit=1
            log_msg "IP $1 on $2 now belongs to another device; revoked $s_h"
            continue
        fi
        printf '%s|%s|%s|%s|%s\n' "$s_h" "$s_ip" "$s_if" "$s_mac" "$s_rest" >> "$rc_tmp"
    done < "$STATE_FILE"
    if [ "$rc_hit" = "1" ]; then
        mv -f "$rc_tmp" "$STATE_FILE"
        CHANGED=1
    else
        rm -f "$rc_tmp"
    fi
}

state_set_status_by_ip() {
    # $1 ip  $2 iface  $3 new status
    [ -f "$STATE_FILE" ] || return 0
    ss_tmp="$RUNTIME_DIR/.state_ss.$$"
    : > "$ss_tmp"
    ss_hit=0
    while IFS='|' read -r s_h s_ip s_if s_mac s_ts s_st s_fp s_gwm; do
        [ -n "$s_h" ] || continue
        if [ "$s_ip" = "$1" ] && [ "$s_if" = "$2" ] && [ "${s_st:-active}" != "$3" ]; then
            s_st="$3"
            ss_hit=1
            log_msg "$s_h ($1) unreachable; mapping suspended"
        fi
        printf '%s|%s|%s|%s|%s|%s|%s|%s\n' "$s_h" "$s_ip" "$s_if" "$s_mac" "$s_ts" "${s_st:-active}" "$s_fp" "$s_gwm" >> "$ss_tmp"
    done < "$STATE_FILE"
    if [ "$ss_hit" = "1" ]; then
        mv -f "$ss_tmp" "$STATE_FILE"
        CHANGED=1
    else
        rm -f "$ss_tmp"
    fi
}

state_has_active_ip() {
    [ -f "$STATE_FILE" ] || return 1
    while IFS='|' read -r s_h s_ip s_if s_mac s_ts s_st s_rest; do
        if [ "$s_ip" = "$1" ] && [ "$s_if" = "$2" ] && [ "${s_st:-active}" = "active" ]; then
            return 0
        fi
    done < "$STATE_FILE"
    return 1
}

probe_ip() {
    ping -c 1 -W 1 -I "$2" "$1" >/dev/null 2>&1 && return 0
    ping -c 1 -W 1 "$1" >/dev/null 2>&1
}

probe_allowed() {
    [ "$1" = "force" ] && return 0
    pa_now="$(now_epoch)"
    pa_last="$(cat "$PROBE_STAMP" 2>/dev/null)"
    case "$pa_last" in *[!0-9]*|"") pa_last=0 ;; esac
    [ $((pa_now - pa_last)) -ge 20 ] || return 1
    printf '%s\n' "$pa_now" > "$PROBE_STAMP"
    return 0
}

probe_and_match() {
    probe_ip "$1" "$2" || return 1
    pm_line="$(ip -4 neigh show "$1" dev "$2" 2>/dev/null)"
    pm_mac="$(extract_mac_from_rest "$pm_line")"
    pm_state="$(extract_state_from_rest "$pm_line")"
    [ -n "$pm_mac" ] || return 1
    handle_neighbor "$1" "$2" "$pm_mac" "$pm_state" "probe"
}

# Suspend mappings whose network is gone (interface down, other subnet/gateway, other router MAC);
# re-probe remembered devices once their network is back. Lock must be held.
check_networks() {
    [ -s "$STATE_FILE" ] || return 0
    cn_tmp="$RUNTIME_DIR/.state_cn.$$"
    cn_probe="$RUNTIME_DIR/.probe_list.$$"
    : > "$cn_tmp"
    : > "$cn_probe"
    cn_changed=0
    while IFS='|' read -r s_h s_ip s_if s_mac s_ts s_st s_fp s_gwm; do
        [ -n "$s_h" ] || continue
        netinfo "$s_if"
        case "${s_st:-active}" in
            active)
                if [ -z "$s_fp" ]; then
                    if [ -n "$NI_ADDR" ]; then
                        s_fp="$NI_ADDR@$NI_GW"; s_gwm="$NI_GWMAC"; s_st="active"
                    else
                        s_st="stale"
                    fi
                    cn_changed=1
                elif ! net_matches "$s_fp" "$s_gwm"; then
                    s_st="stale"
                    cn_changed=1
                    log_msg "Network changed on $s_if; suspended $s_h ($s_ip)"
                elif [ -z "$s_gwm" ] && [ -n "$NI_GWMAC" ]; then
                    s_gwm="$NI_GWMAC"
                    cn_changed=1
                fi
                ;;
            *)
                s_st="stale"
                if net_matches "$s_fp" "$s_gwm"; then
                    printf '%s|%s\n' "$s_ip" "$s_if" >> "$cn_probe"
                fi
                ;;
        esac
        printf '%s|%s|%s|%s|%s|%s|%s|%s\n' "$s_h" "$s_ip" "$s_if" "$s_mac" "$s_ts" "${s_st:-active}" "$s_fp" "$s_gwm" >> "$cn_tmp"
    done < "$STATE_FILE"
    if [ "$cn_changed" = "1" ]; then
        mv -f "$cn_tmp" "$STATE_FILE"
        CHANGED=1
    else
        rm -f "$cn_tmp"
    fi
    if [ -s "$cn_probe" ] && probe_allowed "$1"; then
        while IFS='|' read -r p_ip p_if; do
            probe_and_match "$p_ip" "$p_if"
        done < "$cn_probe"
    fi
    rm -f "$cn_probe"
}

# --------------------------------------------------------- neighbor events

# Core matcher; lock must be held. Sets CHANGED=1 when state changed.
handle_neighbor() {
    ev_ip="$1"; ev_if="$2"; ev_mac="$3"; ev_state="$4"; ev_mode="$5"

    is_ipv4 "$ev_ip" || return 0
    validate_iface "$ev_if" || return 0

    case "$ev_state" in
        FAILED)
            if state_has_active_ip "$ev_ip" "$ev_if"; then
                probe_ip "$ev_ip" "$ev_if" || state_set_status_by_ip "$ev_ip" "$ev_if" "stale"
            fi
            return 0
            ;;
        INCOMPLETE|NONE|"") return 0 ;;
    esac

    state_revoke_conflicts "$ev_ip" "$ev_if" "$ev_mac"

    case "$ev_mode" in
        live)
            if [ "$ONLY_REACHABLE_LIVE" = "1" ]; then
                case "$ev_state" in REACHABLE|PERMANENT) ;; *) return 0 ;; esac
            fi
            ;;
        scan_primary)
            case "$ev_state" in REACHABLE|PERMANENT) ;; *) return 0 ;; esac
            ;;
        probe)
            case "$ev_state" in REACHABLE|PERMANENT|DELAY|PROBE) ;; *) return 0 ;; esac
            ;;
        scan_fallback)
            case "$ev_state" in STALE|DELAY|PROBE) ;; *) return 0 ;; esac
            is_iface_up_ipv4 "$ev_if" || return 0
            ;;
    esac

    [ -f "$RULES_FILE" ] || return 0
    while IFS='|' read -r hn_en hn_host hn_suf hn_mac hn_note hn_scope; do
        [ "$hn_en" = "1" ] || continue
        [ -n "$hn_host" ] || continue
        [ -n "$hn_suf" ] || [ -n "$hn_mac" ] || continue

        if [ -n "$hn_suf" ]; then
            case "$ev_ip" in
                *"$hn_suf") ;;
                *) continue ;;
            esac
        fi
        if [ -n "$hn_mac" ]; then
            [ "$ev_mac" = "$hn_mac" ] || continue
        fi

        rule_allows_iface "$hn_scope" "$ev_if" || continue

        if [ "$ev_mode" = "scan_fallback" ] && [ -n "$SCAN_HIT" ] && [ -f "$SCAN_HIT" ]; then
            grep -Fxq "$hn_host" "$SCAN_HIT" 2>/dev/null && continue
        fi
        if [ "$ev_mode" = "scan_primary" ] && [ -n "$SCAN_HIT" ]; then
            printf '%s\n' "$hn_host" >> "$SCAN_HIT"
        fi

        update_state_entry "$hn_host" "$ev_ip" "$ev_if" "$ev_mac"
    done < "$RULES_FILE"
    return 0
}

flush_state_to_hosts() {
    acquire_lock || { log_msg "Busy: hosts update postponed"; return 1; }
    load_settings
    if ! resolve_hosts_target_now; then
        release_lock
        return 1
    fi

    fs_desired="$RUNTIME_DIR/.desired.$$"
    : > "$fs_desired"
    if [ "$ENABLED" = "1" ] && [ -f "$STATE_FILE" ] && [ -f "$RULES_FILE" ]; then
        while IFS='|' read -r fs_en fs_host fs_rest; do
            [ "$fs_en" = "1" ] || continue
            [ -n "$fs_host" ] || continue
            if state_get "$fs_host" && [ "$G_ST" = "active" ] && is_ipv4 "$G_IP"; then
                printf '%s %s %s\n' "$G_IP" "$fs_host" "$TAG" >> "$fs_desired"
            fi
        done < "$RULES_FILE"
    fi

    write_managed_block "$HOSTS_TARGET" "$fs_desired"
    fs_rc=$?
    if [ "$fs_rc" = "0" ] && [ "$W_CHANGED" = "1" ]; then
        if [ -s "$fs_desired" ]; then
            fs_summary="$(tr '\n' ';' < "$fs_desired" | sed 's/ # hotspot_auto_hosts//g; s/;$//')"
            log_msg "Updated hosts ($HOSTS_MODE): $fs_summary"
        else
            log_msg "Cleared all managed entries ($HOSTS_MODE)"
        fi
    fi
    rm -f "$fs_desired"
    release_lock
    return "$fs_rc"
}

state_has_iface() {
    [ -f "$STATE_FILE" ] || return 1
    while IFS='|' read -r s_h s_ip s_if s_rest; do
        [ -n "$s_h" ] && [ "$s_if" = "$1" ] && return 0
    done < "$STATE_FILE"
    return 1
}

netchk_due() {
    nc_now="$(now_epoch)"
    nc_last="$(cat "$NETCHK_STAMP" 2>/dev/null)"
    case "$nc_last" in *[!0-9]*|"") nc_last=0 ;; esac
    [ $((nc_now - nc_last)) -ge 5 ] || return 1
    printf '%s\n' "$nc_now" > "$NETCHK_STAMP"
    return 0
}

on_live_neighbor() {
    acquire_lock || return 1
    CHANGED=0
    if state_has_iface "$2" && netchk_due; then
        check_networks
    fi
    handle_neighbor "$1" "$2" "$3" "$4" "live"
    [ "$CHANGED" = "1" ] && flush_state_to_hosts
    release_lock
}

on_network_event() {
    acquire_lock || return 1
    CHANGED=0
    check_networks
    [ "$CHANGED" = "1" ] && flush_state_to_hosts
    release_lock
}

periodic_tick() {
    load_settings
    [ "$ENABLED" = "1" ] || return 0
    acquire_lock || return 1
    CHANGED=0
    check_networks
    [ "$CHANGED" = "1" ] && flush_state_to_hosts
    release_lock
}

scan_neighbors() {
    load_settings
    acquire_lock || { log_msg "Busy: scan skipped"; return 1; }
    CHANGED=0
    if [ "$ENABLED" != "1" ]; then
        flush_state_to_hosts
        sn_rc=$?
        release_lock
        return "$sn_rc"
    fi

    check_networks "$1"

    sn_neigh="$RUNTIME_DIR/.neigh.$$"
    if ! ip -4 neigh show > "$sn_neigh" 2>/dev/null; then
        log_msg "ERROR: reading neighbor table failed; state kept"
        rm -f "$sn_neigh"
        release_lock
        return 1
    fi
    SCAN_HIT="$RUNTIME_DIR/.scan_hit.$$"
    : > "$SCAN_HIT"

    while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        handle_neighbor "$ip" "$iface" "$(extract_mac_from_rest "$rest")" "$(extract_state_from_rest "$rest")" "scan_primary"
    done < "$sn_neigh"

    while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        handle_neighbor "$ip" "$iface" "$(extract_mac_from_rest "$rest")" "$(extract_state_from_rest "$rest")" "scan_fallback"
    done < "$sn_neigh"

    rm -f "$sn_neigh" "$SCAN_HIT"
    SCAN_HIT=""
    flush_state_to_hosts
    sn_rc=$?
    release_lock
    return "$sn_rc"
}

clean_hosts_entries() {
    acquire_lock || { echo "ERR:Busy, please retry"; return 1; }
    : > "$STATE_FILE"
    flush_state_to_hosts
    ch_rc=$?
    release_lock
    return "$ch_rc"
}

# ------------------------------------------------------------------ daemon

proc_start_time() {
    [ -r "/proc/$1/stat" ] || return 1
    pst_line="$(cat "/proc/$1/stat" 2>/dev/null)"
    pst_rest="${pst_line##*) }"
    set -- $pst_rest
    [ "$#" -ge 20 ] || return 1
    shift 19
    printf '%s' "$1"
}

proc_is_our_daemon() {
    [ -n "$1" ] && [ -d "/proc/$1" ] || return 1
    pid_cmd="$(tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null)"
    case "$pid_cmd" in
        *"$MODDIR/service.sh"*|*"/hotspot_auto_hosts/service.sh"*) ;;
        *) return 1 ;;
    esac
    if [ -n "$2" ]; then
        [ "$(proc_start_time "$1")" = "$2" ] || return 1
    fi
    return 0
}

is_daemon_running() {
    [ -f "$PID_FILE" ] || return 1
    read -r idr_pid idr_start < "$PID_FILE" 2>/dev/null
    if proc_is_our_daemon "$idr_pid" "$idr_start"; then
        printf '%s' "$idr_pid"
        return 0
    fi
    return 1
}

write_pid_file() {
    printf '%s %s\n' "$1" "$(proc_start_time "$1")" > "$PID_FILE"
}

# Kill a process and all of its descendants quickly (avoids slow shell /proc loops)
kill_tree() {
    kt_root="$1"
    [ -n "$kt_root" ] || return 0
    kt_pairs="$(ps -A -o PID,PPID 2>/dev/null | awk 'NR>1 && $1~/^[0-9]+$/ && $2~/^[0-9]+$/ {print $1, $2}' 2>/dev/null)"
    if [ -z "$kt_pairs" ]; then
        kt_pairs="$(grep -H '^PPid:' /proc/[0-9]*/status 2>/dev/null | sed 's|^/proc/\([0-9]*\)/status:PPid:[[:space:]]*\([0-9]*\).*|\1 \2|')"
    fi
    if command -v awk >/dev/null 2>&1 && [ -n "$kt_pairs" ]; then
        kt_pids="$(printf '%s\n' "$kt_pairs" | awk -v root="$kt_root" '
            { kids[$2]=kids[$2]" "$1 }
            END {
                q[1]=root; h=1; t=1; seen[root]=1
                while (h<=t) {
                    cur=q[h++]; print cur
                    n=split(kids[cur], a, " ")
                    for (i=1; i<=n; i++) if (a[i]!="" && !seen[a[i]]) { seen[a[i]]=1; q[++t]=a[i] }
                }
            }
        ')"
    else
        kt_pids="$kt_root"
    fi
    for kt_p in $kt_pids; do
        [ "$kt_p" = "$$" ] && continue
        kill "$kt_p" 2>/dev/null
    done
}

stop_daemon() {
    if sd_pid="$(is_daemon_running)"; then
        kill_tree "$sd_pid"
        sleep 0.3 2>/dev/null || sleep 1
    fi
    rm -f "$PID_FILE"
    return 0
}

restart_daemon() {
    stop_daemon
    (/system/bin/sh "$MODDIR/service.sh" --reload </dev/null >/dev/null 2>&1 &)
    sleep 0.5 2>/dev/null || sleep 1
    log_msg "Triggered daemon reload"
}

# ---------------------------------------------------------------- commands

cmd_status() {
    load_settings
    resolve_hosts_target_now >/dev/null 2>&1
    pid="$(is_daemon_running 2>/dev/null || echo '')"
    if [ -n "$pid" ]; then running=1; else running=0; fi
    managed_count="$(grep -cE "$MANAGED_RE" "$HOSTS_TARGET" 2>/dev/null)"
    stale_count=0
    if [ -f "$STATE_FILE" ]; then
        while IFS='|' read -r s_h s_ip s_if s_mac s_ts s_st s_rest; do
            [ -n "$s_h" ] && [ "$s_st" = "stale" ] && stale_count=$((stale_count + 1))
        done < "$STATE_FILE"
    fi
    printf 'VERSION=%s\n' "$(grep '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)"
    printf 'RUNNING=%s\n' "$running"
    printf 'PID=%s\n' "$pid"
    printf 'HOSTS_MODE=%s\n' "$HOSTS_MODE"
    printf 'HOSTS_TARGET=%s\n' "$HOSTS_TARGET"
    printf 'MANAGED_COUNT=%s\n' "${managed_count:-0}"
    printf 'STALE_COUNT=%s\n' "$stale_count"
    printf 'ENABLED=%s\n' "$ENABLED"
    printf 'HOTSPOT_ONLY=%s\n' "$HOTSPOT_ONLY"
    printf 'ONLY_REACHABLE_LIVE=%s\n' "$ONLY_REACHABLE_LIVE"
    printf 'POLL_INTERVAL=%s\n' "$POLL_INTERVAL"
    printf 'IFACE_ALLOW=%s\n' "$IFACE_ALLOW"
}

cmd_list_rules() {
    ensure_defaults
    migrate_rules >/dev/null 2>&1
    while IFS='|' read -r e h s m n sc; do
        [ -n "$h" ] || continue
        printf '%s|%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" "${sc:-inherit}"
    done < "$RULES_FILE"
}

# host|status|ip|iface|time   status: disabled|active|seen|filtered|stale|waiting
rule_status_line() {
    rs_host="$1"
    rs_neigh="$2"
    rule_get "$rs_host" || { printf '%s|missing|||\n' "$rs_host"; return 0; }
    if [ "$R_EN" != "1" ]; then
        printf '%s|disabled|||\n' "$rs_host"
        return 0
    fi
    rs_stale=""
    if state_get "$rs_host"; then
        if [ "$G_ST" = "active" ]; then
            printf '%s|active|%s|%s|%s\n' "$rs_host" "$G_IP" "$G_IFACE" "$G_TS"
            return 0
        fi
        rs_stale="$G_IP|$G_IFACE|$G_TS"
    fi
    rs_seen=""
    rs_filtered=""
    if [ -f "$rs_neigh" ]; then
        while read -r n_ip n_dev n_if n_rest; do
            [ "$n_dev" = "dev" ] || continue
            is_ipv4 "$n_ip" || continue
            n_state="$(extract_state_from_rest "$n_rest")"
            case "$n_state" in FAILED|INCOMPLETE|NONE|"") continue ;; esac
            n_mac="$(extract_mac_from_rest "$n_rest")"
            if [ -n "$R_SUF" ]; then
                case "$n_ip" in *"$R_SUF") ;; *) continue ;; esac
            fi
            if [ -n "$R_MAC" ]; then
                [ "$n_mac" = "$R_MAC" ] || continue
            fi
            if rule_allows_iface "$R_SCOPE" "$n_if"; then
                [ -n "$rs_seen" ] || rs_seen="$n_ip|$n_if"
            else
                [ -n "$rs_filtered" ] || rs_filtered="$n_ip|$n_if"
            fi
        done < "$rs_neigh"
    fi
    if [ -n "$rs_seen" ]; then
        printf '%s|seen|%s|\n' "$rs_host" "$rs_seen"
    elif [ -n "$rs_filtered" ]; then
        printf '%s|filtered|%s|\n' "$rs_host" "$rs_filtered"
    elif [ -n "$rs_stale" ]; then
        printf '%s|stale|%s\n' "$rs_host" "$rs_stale"
    else
        printf '%s|waiting|||\n' "$rs_host"
    fi
}

cmd_rule_status() {
    load_settings
    ensure_defaults
    crs_neigh="$RUNTIME_DIR/.neigh_rs.$$"
    ip -4 neigh show > "$crs_neigh" 2>/dev/null
    if [ -n "$1" ]; then
        rule_status_line "$1" "$crs_neigh"
    else
        while IFS='|' read -r e h rest; do
            [ -n "$h" ] || continue
            rule_status_line "$h" "$crs_neigh"
        done < "$RULES_FILE"
    fi
    rm -f "$crs_neigh"
}

write_rules_from() {
    # $1 temp file built in CONF_DIR
    if [ -f "$1" ]; then
        mv -f "$1" "$RULES_FILE" && return 0
    fi
    rm -f "$1"
    return 1
}

cmd_save_rule() {
    old_host="$1"
    r_en="$2"
    r_host="$3"
    r_suf_raw="$4"
    r_mac_raw="$5"
    r_note_raw="$6"
    r_scope_raw="$7"

    [ "$r_en" = "0" ] || r_en="1"
    validate_hostname "$r_host" || { echo "ERR:Invalid hostname (letters/digits/._- only)"; return 1; }
    if [ -n "$old_host" ]; then
        validate_hostname "$old_host" || { echo "ERR:Invalid original hostname"; return 1; }
    fi
    r_suf="$(normalize_suffix "$r_suf_raw")" || { echo "ERR:Invalid IP suffix (0-255, e.g. .201)"; return 1; }
    r_mac="$(normalize_mac "$r_mac_raw")" || { echo "ERR:Invalid MAC address (e.g. aa:bb:cc:dd:ee:ff)"; return 1; }
    if [ -z "$r_suf" ] && [ -z "$r_mac" ]; then
        echo "ERR:Please provide at least an IP suffix or a MAC address"
        return 1
    fi
    r_note="$(sanitize_note "$r_note_raw")"

    ensure_defaults
    acquire_lock || { echo "ERR:Busy, please retry"; return 1; }
    migrate_rules >/dev/null 2>&1

    if [ -z "$r_scope_raw" ]; then
        if [ -n "$old_host" ] && rule_get "$old_host"; then
            r_scope_raw="$R_SCOPE"
        else
            r_scope_raw="inherit"
        fi
    fi
    r_scope="$(normalize_scope "$r_scope_raw")" || { release_lock; echo "ERR:Invalid network scope / interface name"; return 1; }

    if [ "$r_host" != "$old_host" ] && rule_get "$r_host"; then
        release_lock
        echo "ERR:Hostname already exists: $r_host"
        return 1
    fi

    RTMP="$CONF_DIR/.rules.$$"
    : > "$RTMP" || { release_lock; echo "ERR:Cannot write config"; return 1; }
    replaced=0
    while IFS='|' read -r e h s m n sc; do
        [ -n "$h" ] || continue
        if [ -n "$old_host" ] && [ "$h" = "$old_host" ]; then
            printf '%s|%s|%s|%s|%s|%s\n' "$r_en" "$r_host" "$r_suf" "$r_mac" "$r_note" "$r_scope" >> "$RTMP"
            replaced=1
        else
            printf '%s|%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" "${sc:-inherit}" >> "$RTMP"
        fi
    done < "$RULES_FILE"
    if [ "$replaced" = "0" ]; then
        printf '%s|%s|%s|%s|%s|%s\n' "$r_en" "$r_host" "$r_suf" "$r_mac" "$r_note" "$r_scope" >> "$RTMP"
    fi
    write_rules_from "$RTMP" || { release_lock; echo "ERR:Cannot write config"; return 1; }

    state_del_hosts "$r_host" "$old_host"
    log_msg "Saved rule: $r_host (suffix=$r_suf mac=$r_mac scope=$r_scope enabled=$r_en)"

    scan_neighbors force
    sr_rc=$?
    release_lock
    echo "OK"
    if [ "$sr_rc" != "0" ]; then
        echo "WARN=hosts_write_failed"
    fi
    printf 'RULE_STATUS=%s\n' "$(cmd_rule_status "$r_host")"
    return 0
}

cmd_delete_rule() {
    del_host="$1"
    validate_hostname "$del_host" || { echo "ERR:Invalid hostname"; return 1; }
    ensure_defaults
    acquire_lock || { echo "ERR:Busy, please retry"; return 1; }
    RTMP="$CONF_DIR/.rules.$$"
    : > "$RTMP"
    while IFS='|' read -r e h s m n sc; do
        [ -n "$h" ] || continue
        [ "$h" = "$del_host" ] && continue
        printf '%s|%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" "${sc:-inherit}" >> "$RTMP"
    done < "$RULES_FILE"
    write_rules_from "$RTMP" || { release_lock; echo "ERR:Cannot write config"; return 1; }
    state_del_hosts "$del_host"
    log_msg "Deleted rule: $del_host"
    flush_state_to_hosts
    dr_rc=$?
    release_lock
    echo "OK"
    [ "$dr_rc" = "0" ] || echo "WARN=hosts_write_failed"
    return 0
}

cmd_toggle_rule() {
    t_host="$1"
    t_en="$2"
    [ "$t_en" = "0" ] || t_en="1"
    validate_hostname "$t_host" || { echo "ERR:Invalid hostname"; return 1; }
    ensure_defaults
    acquire_lock || { echo "ERR:Busy, please retry"; return 1; }
    RTMP="$CONF_DIR/.rules.$$"
    : > "$RTMP"
    while IFS='|' read -r e h s m n sc; do
        [ -n "$h" ] || continue
        if [ "$h" = "$t_host" ]; then
            printf '%s|%s|%s|%s|%s|%s\n' "$t_en" "$h" "$s" "$m" "$n" "${sc:-inherit}" >> "$RTMP"
        else
            printf '%s|%s|%s|%s|%s|%s\n' "$e" "$h" "$s" "$m" "$n" "${sc:-inherit}" >> "$RTMP"
        fi
    done < "$RULES_FILE"
    write_rules_from "$RTMP" || { release_lock; echo "ERR:Cannot write config"; return 1; }
    log_msg "Toggled rule: $t_host -> $t_en"
    if [ "$t_en" = "1" ]; then
        scan_neighbors force
    else
        flush_state_to_hosts
    fi
    tr_rc=$?
    release_lock
    echo "OK"
    [ "$tr_rc" = "0" ] || echo "WARN=hosts_write_failed"
    printf 'RULE_STATUS=%s\n' "$(cmd_rule_status "$t_host")"
    return 0
}

cmd_save_settings() {
    s_en="$1"
    s_hot="$2"
    s_reach="$3"
    s_poll="$4"
    s_allow_raw="$5"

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
    NIL_BAD=""
    if ! s_allow="$(normalize_iface_list "$s_allow_raw")"; then
        s_allow="$(printf '%s' "$s_allow_raw" | tr -cd 'A-Za-z0-9_., -')"
        echo "ERR:Invalid interface name in allow list (letters/digits/._- , max 15 chars): ${s_allow:-?}"
        return 1
    fi

    acquire_lock || { echo "ERR:Busy, please retry"; return 1; }
    CTMP="$CONF_DIR/.settings.$$"
    if ! cat > "$CTMP" <<EOF
ENABLED=$s_en
HOTSPOT_ONLY=$s_hot
ONLY_REACHABLE_LIVE=$s_reach
POLL_INTERVAL=$s_poll
IFACE_ALLOW=$s_allow
EOF
    then
        rm -f "$CTMP"
        release_lock
        echo "ERR:Cannot write config"
        return 1
    fi
    mv -f "$CTMP" "$CONF_FILE"
    log_msg "Settings saved: ENABLED=$s_en HOTSPOT_ONLY=$s_hot REACHABLE_LIVE=$s_reach POLL=${s_poll}s ALLOW=${s_allow:-none}"
    scan_neighbors force
    ss_rc=$?
    release_lock
    restart_daemon
    echo "OK"
    [ "$ss_rc" = "0" ] || echo "WARN=hosts_write_failed"
    return 0
}

# ip|iface|mac|state|is_hotspot|allowed_by_global_policy
cmd_list_neighbors() {
    load_settings
    ip -4 neigh show 2>/dev/null | while read -r ip dev iface rest; do
        [ "$dev" = "dev" ] || continue
        is_ipv4 "$ip" || continue
        mac="$(extract_mac_from_rest "$rest")"
        state="$(extract_state_from_rest "$rest")"
        case "$state" in FAILED|NONE|INCOMPLETE|"") continue ;; esac
        if is_hotspot_iface "$iface"; then ishot=1; else ishot=0; fi
        if is_iface_allowed "$iface"; then allowed=1; else allowed=0; fi
        printf '%s|%s|%s|%s|%s|%s\n' "$ip" "$iface" "$mac" "$state" "$ishot" "$allowed"
    done
}

# host|ip|iface|mac|time|status   status: active (in hosts) | pending (write failed) | stale
cmd_list_managed() {
    resolve_hosts_target_now >/dev/null 2>&1
    [ -f "$STATE_FILE" ] || return 0
    lm_hosts="$RUNTIME_DIR/.lm.$$"
    grep -E "$MANAGED_RE" "$HOSTS_TARGET" > "$lm_hosts" 2>/dev/null
    while IFS='|' read -r s_h s_ip s_if s_mac s_ts s_st s_rest; do
        [ -n "$s_h" ] || continue
        rule_get "$s_h" || continue
        [ "$R_EN" = "1" ] || continue
        lm_st="${s_st:-active}"
        if [ "$lm_st" = "active" ]; then
            grep -Fxq "$s_ip $s_h $TAG" "$lm_hosts" 2>/dev/null || lm_st="pending"
        fi
        printf '%s|%s|%s|%s|%s|%s\n' "$s_h" "$s_ip" "$s_if" "$s_mac" "$s_ts" "$lm_st"
    done < "$STATE_FILE"
    rm -f "$lm_hosts"
}

case "$1" in
    __source_only__) ;;
    init) init_hosts_target ;;
    migrate) ensure_defaults; migrate_rules ;;
    status) cmd_status ;;
    list-rules) cmd_list_rules ;;
    rule-status) shift; cmd_rule_status "$@" ;;
    save-rule) shift; cmd_save_rule "$@"; exit $? ;;
    delete-rule) shift; cmd_delete_rule "$@"; exit $? ;;
    toggle-rule) shift; cmd_toggle_rule "$@"; exit $? ;;
    save-settings) shift; cmd_save_settings "$@"; exit $? ;;
    list-neighbors) cmd_list_neighbors ;;
    list-managed) cmd_list_managed ;;
    sync)
        if scan_neighbors force; then echo "OK"; else echo "ERR:Sync failed (see logs)"; exit 1; fi
        ;;
    clean)
        if clean_hosts_entries; then echo "OK"; else echo "ERR:Clean failed (see logs)"; exit 1; fi
        ;;
    restart) restart_daemon && echo "OK" ;;
    stop) stop_daemon && echo "OK" ;;
    logs) [ -f "$LOG_FILE" ] && cat "$LOG_FILE" ;;
    clear-logs) : > "$LOG_FILE" && echo "OK" ;;
    *)
        echo "Usage: ctl.sh {init|migrate|status|list-rules|rule-status|save-rule|delete-rule|toggle-rule|save-settings|list-neighbors|list-managed|sync|clean|restart|stop|logs|clear-logs}"
        exit 1
        ;;
esac
