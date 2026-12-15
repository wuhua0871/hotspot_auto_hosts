# Hotspot Auto Hosts

[English](#english) | [中文说明](#中文说明)

---

## English

A lightweight, event-driven Magisk / KernelSU / APatch module that automatically tracks devices connected to your Android hotspot or tethering network and updates `/etc/hosts` in real time.

Modern Android (10+) randomizes the hotspot subnet every time you toggle Wi-Fi Hotspot (e.g. `10.x.x.x/24` or `192.168.x.x/24`), breaking saved SMB / SSH / WebDAV / local server bookmarks. **Hotspot Auto Hosts** solves this cleanly so you can always connect using a fixed custom hostname (e.g. `mypc`, `nas`).

### Features
- **Event-Driven & Low Power**: Uses `ip -4 monitor neigh` (blocks silently with near-zero CPU when idle) with automatic polling fallback for minimal ROMs.
- **Offline WebUI (KsuWebUI / KernelSU / APatch / MMRL)**:
  - Add, edit, toggle, and delete multiple hostname rules.
  - **One-Tap Device Import**: Browse live IPv4 neighbors and import a device's **MAC address** directly into a rule.
  - Switch between English and Chinese (`EN / 中`) offline, with automatic light/dark theme.
- **Anti-Hijack & Anti-Rollback Protection**:
  - **MAC Address Binding**: Survives DHCP IP changes and prevents hostname spoofing on public Wi-Fi.
  - **Hotspot-Only Interface Guard**: Limits updates to hotspot/tethering interfaces (`ap*`, `swlan*`, `softap*`, `wlan1-3`, `rndis*`, `usb*`, etc.) by default, with optional custom allowlist.
  - **Active-Only Live Updates**: Ignores aging `STALE` events during live monitoring so old subnets never overwrite newly connected IPs.
- **AdAway / Large Hosts Safe**: Streams updates via temp files without loading `/etc/hosts` into shell variables (no `ARG_MAX` truncation), places managed entries at the top for instant lookup, and skips writes when unchanged.
- **Zero-Residue Uninstall**:
  - Dynamically reuses Magisk Systemless Hosts / `bindhosts` if present, or bind-mounts an isolated module-local copy when absent — never modifies system partitions or Android settings.
  - All managed lines carry `# hotspot_auto_hosts`; `uninstall.sh` cleanly removes every managed entry on uninstall while preserving all existing hosts rules byte-for-byte.
- **Magisk / KernelSU Action Button**: Tap **Action** in Magisk 28+ or KernelSU to trigger an immediate sync and view active mappings.

### Requirements
- Rooted Android device with **Magisk v20.4+**, **KernelSU**, or **APatch**.
- Optional (recommended for Magisk): **KsuWebUI** or **MMRL** to open the built-in WebUI settings panel.

### Installation & Quick Start
1. Download `hotspot_auto_hosts-v2.0.0.zip` from [Releases](https://github.com/wuhua0871/hotspot_auto_hosts/releases).
2. Flash the zip in Magisk / KernelSU / APatch and **reboot**.
3. Turn on your hotspot and connect your target laptop/NAS.
4. Open **KsuWebUI** (or KernelSU WebUI) → **Hotspot Auto Hosts**:
   - Go to **Devices** → tap **Import as Rule** next to your device → enter a hostname (e.g. `mypc`) and save.
   - Or enable/edit the pre-installed example rule (`mypc`) on the **Overview** tab.
5. Connect to `mypc` in your file manager (SMB), SSH client, or browser.

### Uninstall
Uninstall **Hotspot Auto Hosts** in your root manager and **reboot**. `uninstall.sh` automatically stops the daemon and removes all `# hotspot_auto_hosts` entries from any shared hosts file, leaving zero residue.

### Contact & Feedback
- GitHub Issues: [wuhua0871/hotspot_auto_hosts/issues](https://github.com/wuhua0871/hotspot_auto_hosts/issues)
- Email: `wuhua0871@live.cn`

---

## 中文说明

一款轻量、事件驱动的 Magisk / KernelSU / APatch 模块：自动监听手机热点 / 共享局域网内的设备，实时更新 `/etc/hosts` 自定义主机名解析。

Android 10+ 每次开关热点都会随机更换子网网段，导致文件管理器里保存的 SMB / SSH / WebDAV 地址频繁失效。安装 **Hotspot Auto Hosts** 后，只需填一次自定义主机名（如 `mypc`），无论热点网段怎么变都能直接连通。

### 核心特性
- **事件驱动、几乎零耗电**：基于 `ip -4 monitor neigh` 阻塞监听，平时不占 CPU；若精简 ROM 不支持则自动降级为低频轮询。
- **离线可视化设置面板（支持 KsuWebUI / KernelSU / APatch / MMRL）**：
  - 多条设备规则增删改查与独立开关，支持 **MAC 地址**、**IP 尾号** 或两者双校验。
  - **发现设备一键导入**：直接读取手机邻居表，点一下就能把连上热点的电脑/NAS 的 MAC 导入规则，无需手抄。
  - 支持中/英文一键切换，自动适配深浅色模式，100% 离线运行。
- **防误判、防旧 IP 回滚、兼容大体积 hosts**：
  - 默认开启「仅匹配热点/共享接口」，防止连外部 Wi-Fi 时被同尾号设备误改。
  - 实时监听屏蔽 `STALE` 老化事件，杜绝切子网后回滚覆盖旧 IP。
  - 流式覆写 `/etc/hosts` 并置于顶部，安全兼容 AdAway 等数万行去广告 hosts，内容未变时零写入保护闪存。
- **卸载零残留、不影响手机系统设置**：
  - 自动检测系统 hosts 环境：已开 Magisk Systemless Hosts / `bindhosts` 时带标记安全复用；未开启时由模块独立 `mount --bind`，不改系统分区与系统设置。
  - 内置 `uninstall.sh`，卸载并重启后精准清理全部本模块标记行，原有 hosts 逐字节无损还原。

### 安装与使用
1. 从 [Releases](https://github.com/wuhua0871/hotspot_auto_hosts/releases) 下载 `hotspot_auto_hosts-v2.0.0.zip`，在 Magisk / KernelSU / APatch 中刷入并**重启手机**。
2. 打开手机热点并让电脑 / NAS 连上热点。
3. 打开 **KsuWebUI**（或 KernelSU WebUI）→ 点击 **Hotspot Auto Hosts**：
   - 切换到 **「发现设备」** → 找到目标设备点 **「一键导入为规则」** → 填主机名（如 `mypc`）保存即刻生效；
   - 也可直接在首页启用/编辑预置的示例规则 `mypc`。
4. 在文件管理器（MT 管理器、Solid Explorer、MiXplorer 等）中将 SMB 地址设为对应主机名即可直连。

### 反馈与联系
- GitHub Issues：[wuhua0871/hotspot_auto_hosts/issues](https://github.com/wuhua0871/hotspot_auto_hosts/issues)
- 联系邮箱：`wuhua0871@live.cn`

### 许可证
[MIT License](LICENSE)
