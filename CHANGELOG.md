# Changelog

## v2.1.0 (2026-12-17)
- **Per-rule network scope**: Each rule can now choose `Follow global`, `Hotspot / tethering only`, `Specific interface(s)` (e.g. `wlan0` for a home Wi-Fi NAS without disabling global hotspot protection), or `All interfaces`.
- **Automatic v2.0.0 upgrade migration**: Preserves all existing `settings.conf` and `rules.tsv` entries, backs up `rules.tsv.v200.bak`, and automatically assigns an interface scope to previously imported non-hotspot rules (such as `wlan0`) so they start working immediately.
- **Stale & takeover protection without idle deadlock**:
  - Immediately revokes a mapping if another MAC takes over the same IP on the same interface.
  - Tracks per-interface network fingerprint (interface IPv4/prefix, default gateway IP, and router gateway MAC) during live `ip -4 monitor neigh` events (plus a low-frequency 5-minute safety tick) to suspend mappings immediately when switching Wi-Fi networks or leaving a hotspot, and automatically re-probes when returning, with zero extra background wakeups.
  - Verifies `FAILED` neighbor events with a quick ping probe before suspending, while keeping idle ARP-aged entries active on the same unchanged network.
- **Bug fixes & hardening**:
  - Fixed interface allowlist saving (`tr` character range bug that silently cleared `IFACE_ALLOW`) and added per-interface validation without overwriting existing config on error.
  - Fixed dotted hostnames (e.g. `a.b`) accidentally deleting other state entries (e.g. `axb`) by switching to exact field matching.
  - Tightened managed hosts line matching to exact `<IPv4> <hostname> # hotspot_auto_hosts` format so similar user comments are never touched.
  - Added in-place hosts write verification, external modification retry, backup/rollback on write failure, owner-verified re-entrant locking, per-task scan isolation, `device:inode` bind-mount verification, and script-path + start-time daemon PID verification.
- **WebUI improvements**: Honest per-rule status badges (`Active`, `Suspended`, `Filtered`, `Waiting`, `Disabled`), non-destructive device import (no longer overwrites the example rule), and clear warnings for suffix-only wide-scope rules or write errors.

## v2.0.0 (2026-12-15)
- Initial public release (`id=hotspot_auto_hosts`).
- Event-driven IPv4 neighbor monitoring (`ip -4 monitor neigh`) with automatic polling fallback.
- Offline bilingual (EN/ZH) KsuWebUI / KernelSU WebUI with multi-rule management, one-tap neighbor MAC import, global safety toggles, and runtime logs.
- Dynamic hosts mounting (compatible with Magisk Systemless Hosts, `bindhosts`, AdAway large hosts, KernelSU, and APatch).
- Anti-rollback `STALE` filtering and hotspot/tethering interface guard (`ap*`, `wlan1-3`, `swlan*`, `rndis*`, etc.).
- Built-in Magisk 28+ / KernelSU `action.sh` quick sync button.
- `uninstall.sh` cleanup and upgrade config preservation.
