# Hotspot Auto Hosts

[English](#english) | [中文说明](#中文说明)

---

## English

A lightweight, event-driven Magisk / KernelSU / APatch module that automatically tracks devices connected to your Android hotspot or tethering network and updates `/etc/hosts` in real time.

Modern Android (10+) randomizes the hotspot subnet every time you toggle Wi-Fi Hotspot (e.g. `10.x.x.x/24` or `192.168.x.x/24`), breaking saved SMB / SSH / WebDAV / local server bookmarks. **Hotspot Auto Hosts** solves this cleanly so you can always connect using a fixed custom hostname (e.g. `mypc`, `nas`).

### Features
- **Event-Driven & Low Power**: Uses `ip -4 monitor neigh` (blocks silently with near-zero CPU when idle) with automatic polling fallback for minimal ROMs.
- **Offline WebUI (KsuWebUI / KernelSU / APatch / MMRL)**:
  - Add, edit, toggle, and delete multiple hostname rules with per-rule live status (`Active`, `Suspended`, `Filtered`, `Waiting`).
  - **Per-Rule Network Scope**: Keep global hotspot protection on for hotspot devices while allowing specific rules (such as a home NAS) on `wlan0` with MAC binding.
  - **One-Tap Device Import**: Browse live IPv4 neighbors and import a device's **MAC address** and interface scope directly into a new rule.
  - Switch between English and Chinese (`EN / 中`) offline, with automatic light/dark theme.
- **Anti-Hijack & Network-Change Protection**:
  - **MAC Address Binding**: Survives DHCP IP changes and immediately revokes an entry if another MAC takes over the same IP.
  - **Network Fingerprint Guard**: Suspends mappings automatically when you turn off the hotspot or switch Wi-Fi routers (even across routers sharing the same subnet), and re-probes when you return, without dropping idle devices on the same network.
  - **Active-Only Live Updates**: Ignores aging `STALE` events during live monitoring so old subnets never overwrite newly connected IPs.
- **AdAway / Large Hosts Safe**: Streams updates via verified temp files without loading `/etc/hosts` into shell variables, preserves bind-mount inodes, rolls back on write failure, and skips writes when unchanged.
- **Clean Uninstall**:
  - Dynamically reuses Magisk Systemless Hosts / `bindhosts` if present, or bind-mounts an isolated module-local copy when absent — never modifies system partitions or Android settings.
  - Managed lines match an exact `<IPv4> <hostname> # hotspot_auto_hosts` format; `uninstall.sh` removes every managed entry on uninstall while leaving unrelated entries and similar comments intact.
- **Magisk / KernelSU Action Button**: Tap **Action** in Magisk 28+ or KernelSU to trigger an immediate sync and view active mappings.

### Requirements
- Rooted Android device with **Magisk v20.4+**, **KernelSU**, or **APatch**.
- Optional (recommended for Magisk): **KsuWebUI** or **MMRL** to open the built-in WebUI settings panel.

### Installation & Quick Start
1. Download the latest `hotspot_auto_hosts-v*.zip` from [Releases](https://github.com/wuhua0871/hotspot_auto_hosts/releases).
2. Flash the zip in Magisk / KernelSU / APatch and **reboot**.
3. Turn on your hotspot and connect your target laptop/NAS.
4. Open **KsuWebUI** (or KernelSU WebUI) → **Hotspot Auto Hosts**:
   - Go to **Devices** → tap **Import as Rule** next to your device → enter a hostname (e.g. `mypc`) and save.
   - Or enable/edit the pre-installed example rule (`mypc`) on the **Overview** tab.
5. Connect to `mypc` in your file manager (SMB), SSH client, or browser.

### Uninstall
Uninstall **Hotspot Auto Hosts** in your root manager and **reboot**. `uninstall.sh` stops the daemon and removes all entries written by this module from any shared hosts file; the module directory and its bind mount are removed after reboot.

### Contact & Feedback
- GitHub Issues: [wuhua0871/hotspot_auto_hosts/issues](https://github.com/wuhua0871/hotspot_auto_hosts/issues)
- Email: `wuhua0871@live.cn`

---

## 中文说明

一款轻量、事件驱动的 Magisk / KernelSU / APatch 模块：自动监听手机热点 / 共享局域网内的设备，实时更新 `/etc/hosts` 自定义主机名解析。

Android 10+ 每次开关热点都会随机更换子网网段，导致文件管理器里保存的 SMB / SSH / WebDAV 地址频繁失效。安装 **Hotspot Auto Hosts** 后，只需填一次自定义主机名（如 `mypc`），无论热点网段怎么变都能直接连通。

### 核心特性
- **事件驱动、几乎零耗电**：基于 `ip -4 monitor neigh` 阻塞监听，平时不占 CPU；若精简 ROM 不支持则自动降级。
- **离线可视化设置面板（支持 KsuWebUI / KernelSU / APatch / MMRL）**：
  - 多条设备规则增删改查与独立开关，支持 **MAC 地址**、**IP 尾号** 或两者双校验，并实时显示每条规则状态（已生效 / 已暂停 / 被范围过滤 / 等待设备）。
  - **按规则独立设置网络范围**：支持「跟随全局 / 仅热点 / 指定接口 / 全部接口」，可在保持全局热点保护的同时，为家里 Wi-Fi（如 `wlan0`）上的 NAS 单独放行并绑定 MAC。
  - **发现设备一键导入**：直接读取手机邻居表，一键导入设备 MAC 与对应网络范围，不覆盖已有示例规则。
  - 支持中/英文一键切换，自动适配深浅色模式，100% 离线运行。
- **防串网、防旧 IP 残留、兼容大体积 hosts**：
  - 同 IP 被其他 MAC 占用时立即撤销旧映射；关闭热点或切换 Wi-Fi 路由器（含网关 MAC 变化）时自动暂停旧映射，回到原网络自动探测恢复，同网待机不断连。
  - 实时监听屏蔽 `STALE` 老化事件，杜绝切子网后回滚覆盖旧 IP。
  - 流式覆写 `/etc/hosts` 并校验回滚，安全兼容 AdAway 等大体积 hosts，内容未变时零写入保护闪存。
- **卸载清理干净、不影响手机系统设置**：
  - 自动检测系统 hosts 环境：已开 Magisk Systemless Hosts / `bindhosts` 时带标记复用；未开启时由模块独立 `mount --bind`，不改系统分区与系统设置。
  - 内置 `uninstall.sh`，按精确格式清理本模块写入的全部记录，不误伤用户原有注释与其他 hosts 条目，重启后模块目录与挂载一并移除。

### 安装与使用
1. 从 [Releases](https://github.com/wuhua0871/hotspot_auto_hosts/releases) 下载最新版 `hotspot_auto_hosts-v*.zip`，在 Magisk / KernelSU / APatch 中刷入并**重启手机**。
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
