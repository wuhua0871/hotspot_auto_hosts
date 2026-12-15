# Changelog

## v2.0.0 (2026-12-15)
- Initial public release (`id=hotspot_auto_hosts`).
- Event-driven IPv4 neighbor monitoring (`ip -4 monitor neigh`) with automatic polling fallback.
- Offline bilingual (EN/ZH) KsuWebUI / KernelSU WebUI with multi-rule management, one-tap neighbor MAC import, global safety toggles, and runtime logs.
- Dynamic hosts mounting (compatible with Magisk Systemless Hosts, `bindhosts`, AdAway large hosts, KernelSU, and APatch).
- Anti-rollback `STALE` filtering and hotspot/tethering interface guard (`ap*`, `wlan1-3`, `swlan*`, `rndis*`, etc.).
- Built-in Magisk 28+ / KernelSU `action.sh` quick sync button.
- Zero-residue `uninstall.sh` cleanup and upgrade config preservation.
