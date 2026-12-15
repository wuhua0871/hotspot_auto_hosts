#!/system/bin/sh
# Hotspot Auto Hosts installer (Magisk / KernelSU / APatch)

ui_print "***************************************"
ui_print "  Hotspot Auto Hosts v2.0.0"
ui_print "***************************************"

OLD_MODDIR="/data/adb/modules/hotspot_auto_hosts"

mkdir -p "$MODPATH/config" "$MODPATH/runtime"

# Preserve existing user configuration and rules on upgrade
if [ -f "$OLD_MODDIR/config/settings.conf" ]; then
    ui_print "- Preserving existing settings.conf"
    cp -f "$OLD_MODDIR/config/settings.conf" "$MODPATH/config/settings.conf"
fi

if [ -f "$OLD_MODDIR/config/rules.tsv" ]; then
    ui_print "- Preserving existing rules.tsv"
    cp -f "$OLD_MODDIR/config/rules.tsv" "$MODPATH/config/rules.tsv"
fi

# Inform user about detected hosts environment (dynamically handled on boot)
if [ -d "/data/adb/modules/hosts" ] && [ ! -f "/data/adb/modules/hosts/disable" ] && [ ! -f "/data/adb/modules/hosts/remove" ]; then
    ui_print "- Detected Magisk Systemless Hosts"
    ui_print "  Entries will be tagged and cleanly removed on uninstall"
elif [ -d "/data/adb/modules/bindhosts" ] && [ ! -f "/data/adb/modules/bindhosts/disable" ] && [ ! -f "/data/adb/modules/bindhosts/remove" ]; then
    ui_print "- Detected bindhosts module"
    ui_print "  Entries will be tagged and cleanly removed on uninstall"
else
    ui_print "- No external hosts module detected"
    ui_print "  Module will bind-mount its own isolated hosts copy at boot"
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/bin/ctl.sh" 0 0 0755

ui_print "- Installation complete! Please reboot your device."
ui_print "- Open KsuWebUI / KernelSU WebUI -> 'Hotspot Auto Hosts' to configure rules."
