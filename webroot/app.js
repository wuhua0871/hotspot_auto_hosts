(() => {
  const MODDIR = "/data/adb/modules/hotspot_auto_hosts";
  const CTL = `${MODDIR}/bin/ctl.sh`;

  const I18N = {
    zh: {
      envBanner: "未检测到 KsuWebUI / KernelSU Root 接口，请在 KsuWebUI 或 KernelSU WebUI 中打开本页面。",
      tabOverview: "概览与规则",
      tabDevices: "发现设备",
      tabSettings: "设置与日志",
      statusTitle: "运行状态",
      metaMode: "Hosts 模式",
      metaCount: "已写入记录",
      metaIface: "接口保护",
      metaPid: "服务 PID",
      btnSync: "立即扫描",
      btnRestart: "重启服务",
      btnClean: "清理记录",
      activeTitle: "当前生效的 Hosts 映射",
      rulesTitle: "设备映射规则",
      btnAddRule: "+ 新增规则",
      devicesTitle: "局域网 / 热点在线设备",
      btnRescan: "重新扫描",
      devicesDesc: "展示系统邻居表（ip -4 neigh）中发现的设备。点击「一键导入为规则」即可绑定其 MAC 地址，避免公共 Wi-Fi 误判。",
      settingsTitle: "全局设置",
      setEnabledTitle: "启用自动监听服务",
      setEnabledDesc: "关闭后暂停自动写入，无需卸载模块",
      setHotspotTitle: "仅匹配热点 / 共享接口（推荐）",
      setHotspotDesc: "防止连接外部 Wi-Fi 时因相同 IP 尾号误改解析",
      setReachableTitle: "实时监听仅接受活跃设备",
      setReachableDesc: "忽略老化 STALE 事件，防止切子网后回滚为旧 IP",
      setAllowLabel: "额外放行接口白名单（选填，逗号分隔）",
      setAllowPh: "例如：wlan0, eth0",
      setPollLabel: "降级轮询间隔（秒，5~300）",
      setPollTip: "仅在精简 ROM 不支持 ip monitor 时启用，正常事件驱动几乎零耗电",
      btnSaveSettings: "保存设置并重载服务",
      logsTitle: "运行日志",
      btnRefresh: "刷新",
      btnClearLogs: "清空",
      safetyTitle: "零残留与安全说明",
      safety1: "所有配置、日志与私有 hosts 副本均保存在模块自身目录内，不改动系统分区与系统设置。",
      safety2: "复用 Magisk Systemless Hosts / bindhosts 时，每条记录带专属标记，卸载模块时由 uninstall.sh 自动精准清除，不破坏 AdAway 等原有 hosts。",
      safety3: "卸载时清除本模块写入的所有 hosts 记录，重启后模块目录与挂载一并移除。",
      formScopeLabel: "生效网络范围",
      scopeInherit: "跟随全局设置",
      scopeHotspot: "仅热点 / 共享接口",
      scopeIface: "指定接口",
      scopeAll: "全部接口",
      formScopeIfacePh: "例如：wlan0（多个用逗号分隔）",
      formScopeTip: "家里 Wi-Fi 下的 NAS 建议选「指定接口」并填 wlan0，同时绑定 MAC",
      scopeWideWarn: "范围较宽且只按 IP 尾号匹配：其他网络中同尾号的设备也会被匹配，建议绑定 MAC",
      errNoScopeIface: "请填写接口名（如 wlan0）",
      scopeLabel: "范围",
      stActive: "已生效",
      stStale: "已暂停（网络已切换或不可达）",
      stPending: "待写入",
      stFiltered: (i) => `已发现，但 ${i} 不在本规则的网络范围内`,
      stSeen: "已发现，等待设备活跃",
      stWaiting: "等待设备出现",
      stDisabled: "已停用",
      lastSeen: "上次",
      toastWriteFailed: "规则已保存，但写入 hosts 失败，请查看日志",
      toastSavedFiltered: (h, i) => `${h} 已保存，但设备所在接口 ${i} 被范围过滤`,
      toastSavedWaiting: (h) => `${h} 已保存，等待设备出现`,
      toastSavedActive: (h, ip) => `${h} 已生效 → ${ip}`,
      toastBusy: "后台正忙，请稍后重试",
      formHostLabel: "自定义域名（Hostname）*",
      formHostPh: "例如：mypc",
      formHostTip: "在文件管理器 SMB / SSH / WebDAV 地址中填写此主机名",
      formSuffixLabel: "IP 尾号（选填，0~255）",
      formSuffixPh: "例如：.201（留空则不限尾号）",
      formMacLabel: "设备 MAC 地址（选填，强烈推荐）",
      formMacTip: "IP 尾号与 MAC 至少填一项；绑定 MAC 后不怕 IP 变动或局域网冲突",
      formNoteLabel: "备注（选填）",
      formNotePh: "例如：Laptop / NAS",
      formEnabledLabel: "启用此规则",
      btnCancel: "取消",
      btnConfirm: "确定",
      btnSaveRule: "保存并立即同步",
      running: "监听运行中",
      paused: "已暂停监听",
      stopped: "服务未运行",
      modeSelf: "模块独立挂载（无残留）",
      modeExternal: "复用系统/外部 Hosts",
      modeReadonly: "只读（挂载失败）",
      ifaceHotspot: "仅热点/共享接口",
      ifaceAll: "全部接口",
      none: "无",
      countUnit: "条",
      emptyManaged: "当前 /etc/hosts 中暂无本模块写入的记录",
      emptyRules: "暂无规则，请点击右上角「+ 新增规则」或从「发现设备」导入",
      emptyDevices: "当前未发现邻居设备（请确保设备已连接热点并产生网络通信）",
      scanning: "正在扫描邻居表...",
      activeTag: "已生效",
      edit: "编辑",
      del: "删除",
      hotspotTag: "热点/共享",
      normalNetTag: "普通网络",
      importBtn: "一键导入为规则",
      modalAdd: "新增映射规则",
      modalEdit: "编辑规则：",
      delConfirmTitle: "删除规则",
      delConfirmMsg: (h) => `确定删除规则「${h}」并清理对应 hosts 映射？`,
      cleanConfirmTitle: "清理记录",
      cleanConfirmMsg: "确定清空本模块已写入 /etc/hosts 的所有映射记录？（不影响原有其他 hosts 内容）",
      toastRefreshed: "已刷新",
      toastSynced: "已立即扫描并同步 hosts",
      toastRestarted: "后台监听服务已重载",
      toastCleaned: "已清理本模块写入记录",
      toastSettingsSaved: "设置已保存并重载服务",
      toastLogsCleared: "日志已清空",
      toastSavedRule: (h) => `规则 ${h} 已保存并同步`,
      toastDeletedRule: (h) => `已删除规则 ${h}`,
      toastEnabledRule: (h) => `已启用 ${h}`,
      toastDisabledRule: (h) => `已停用 ${h}`,
      errNoHost: "请填写域名（Hostname）",
      errNoMatcher: "IP 尾号与 MAC 地址至少填写一项",
      noLogs: "暂无运行日志",
      ifaceLabel: "接口",
      updatedLabel: "更新",
      suffixLabel: "IP尾号",
      unknown: "未知",
      importedNote: (i) => `从 ${i} 导入`
    },
    en: {
      envBanner: "KsuWebUI / KernelSU Root bridge not detected. Please open this page inside KsuWebUI or KernelSU.",
      tabOverview: "Overview",
      tabDevices: "Devices",
      tabSettings: "Settings",
      statusTitle: "Service Status",
      metaMode: "Hosts Mode",
      metaCount: "Managed Entries",
      metaIface: "Interface Guard",
      metaPid: "Daemon PID",
      btnSync: "Scan Now",
      btnRestart: "Reload",
      btnClean: "Clean Hosts",
      activeTitle: "Active /etc/hosts Mappings",
      rulesTitle: "Device Rules",
      btnAddRule: "+ Add Rule",
      devicesTitle: "Discovered LAN / Hotspot Devices",
      btnRescan: "Rescan",
      devicesDesc: "Live IPv4 neighbors (ip -4 neigh). Tap 'Import as Rule' to bind a device's MAC address and avoid public Wi-Fi conflicts.",
      settingsTitle: "Global Settings",
      setEnabledTitle: "Enable Auto Monitor",
      setEnabledDesc: "Pause background updates without uninstalling",
      setHotspotTitle: "Hotspot / Tethering Interfaces Only (Recommended)",
      setHotspotDesc: "Prevents matching unrelated devices on external Wi-Fi",
      setReachableTitle: "Live Monitor: Active Devices Only",
      setReachableDesc: "Ignores aging STALE events to prevent rolling back to old IPs",
      setAllowLabel: "Extra Allowed Interfaces (Optional, comma-separated)",
      setAllowPh: "e.g. wlan0, eth0",
      setPollLabel: "Fallback Poll Interval (sec, 5-300)",
      setPollTip: "Used only if ip monitor is unavailable; normal event-driven mode uses near-zero CPU",
      btnSaveSettings: "Save Settings & Reload Daemon",
      logsTitle: "Runtime Logs",
      btnRefresh: "Refresh",
      btnClearLogs: "Clear",
      safetyTitle: "Zero-Residue Guarantee",
      safety1: "All configs, logs, and isolated hosts live inside this module's directory; system partitions and Android settings are untouched.",
      safety2: "When reusing Magisk Systemless Hosts or bindhosts, entries are tagged and precisely stripped by uninstall.sh without touching AdAway rules.",
      safety3: "Uninstalling removes every hosts entry this module wrote; the module directory and its bind mount are gone after reboot.",
      formScopeLabel: "Network Scope",
      scopeInherit: "Follow global setting",
      scopeHotspot: "Hotspot / tethering only",
      scopeIface: "Specific interface(s)",
      scopeAll: "All interfaces",
      formScopeIfacePh: "e.g. wlan0 (comma-separated)",
      formScopeTip: "For a NAS on your home Wi-Fi choose 'Specific interface' with wlan0 and bind its MAC",
      scopeWideWarn: "Wide scope with suffix-only matching: devices with the same IP suffix on other networks will match too. Binding the MAC is recommended.",
      errNoScopeIface: "Please enter an interface name (e.g. wlan0)",
      scopeLabel: "Scope",
      stActive: "Active",
      stStale: "Suspended (network changed / unreachable)",
      stPending: "Pending write",
      stFiltered: (i) => `Seen, but ${i} is outside this rule's scope`,
      stSeen: "Seen, waiting for activity",
      stWaiting: "Waiting for device",
      stDisabled: "Disabled",
      lastSeen: "Last",
      toastWriteFailed: "Rule saved, but writing hosts failed. See logs.",
      toastSavedFiltered: (h, i) => `${h} saved, but interface ${i} is outside its scope`,
      toastSavedWaiting: (h) => `${h} saved, waiting for the device`,
      toastSavedActive: (h, ip) => `${h} is active → ${ip}`,
      toastBusy: "Service busy, please retry",
      formHostLabel: "Hostname *",
      formHostPh: "e.g. mypc",
      formHostTip: "Use this hostname in your SMB / SSH / WebDAV client",
      formSuffixLabel: "IP Suffix (Optional, 0-255)",
      formSuffixPh: "e.g. .201 (leave blank for any IP)",
      formMacLabel: "MAC Address (Optional, Recommended)",
      formMacTip: "Provide at least an IP suffix or MAC; MAC binding survives DHCP IP changes",
      formNoteLabel: "Note (Optional)",
      formNotePh: "e.g. Laptop / NAS",
      formEnabledLabel: "Enable this rule",
      btnCancel: "Cancel",
      btnConfirm: "Confirm",
      btnSaveRule: "Save & Sync Now",
      running: "Running",
      paused: "Paused",
      stopped: "Stopped",
      modeSelf: "Isolated Bind-Mount",
      modeExternal: "Shared System/Hosts Module",
      modeReadonly: "Read-only (Mount Failed)",
      ifaceHotspot: "Hotspot / Tether Only",
      ifaceAll: "All Interfaces",
      none: "None",
      countUnit: "",
      emptyManaged: "No active entries written to /etc/hosts yet",
      emptyRules: "No rules yet. Tap '+ Add Rule' or import from Devices.",
      emptyDevices: "No neighbors found yet. Connect a device to your hotspot first.",
      scanning: "Scanning neighbors...",
      activeTag: "Active",
      edit: "Edit",
      del: "Delete",
      hotspotTag: "Hotspot",
      normalNetTag: "Other Net",
      importBtn: "Import as Rule",
      modalAdd: "Add Mapping Rule",
      modalEdit: "Edit Rule: ",
      delConfirmTitle: "Delete Rule",
      delConfirmMsg: (h) => `Delete rule '${h}' and remove its hosts entry?`,
      cleanConfirmTitle: "Clean Entries",
      cleanConfirmMsg: "Remove all entries added by this module from /etc/hosts? (Other hosts rules are preserved.)",
      toastRefreshed: "Refreshed",
      toastSynced: "Scanned and synced hosts",
      toastRestarted: "Daemon reloaded",
      toastCleaned: "Managed entries cleaned",
      toastSettingsSaved: "Settings saved and daemon reloaded",
      toastLogsCleared: "Logs cleared",
      toastSavedRule: (h) => `Saved and synced '${h}'`,
      toastDeletedRule: (h) => `Deleted '${h}'`,
      toastEnabledRule: (h) => `Enabled '${h}'`,
      toastDisabledRule: (h) => `Disabled '${h}'`,
      errNoHost: "Please enter a hostname",
      errNoMatcher: "Provide at least an IP suffix or MAC address",
      noLogs: "No logs yet",
      ifaceLabel: "Iface",
      updatedLabel: "Updated",
      suffixLabel: "Suffix",
      unknown: "Unknown",
      importedNote: (i) => `Imported from ${i}`
    }
  };

  let lang = (navigator.language || "").toLowerCase().startsWith("zh") ? "zh" : "en";
  try {
    const saved = localStorage.getItem("hah_lang");
    if (saved === "zh" || saved === "en") lang = saved;
  } catch (_) {}

  const t = (key, ...args) => {
    const val = (I18N[lang] && I18N[lang][key]) ?? I18N.en[key] ?? key;
    return typeof val === "function" ? val(...args) : val;
  };

  function applyStaticI18n() {
    document.documentElement.lang = lang === "zh" ? "zh-CN" : "en";
    document.getElementById("btnLang").textContent = lang === "zh" ? "EN" : "中";
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      el.textContent = t(el.dataset.i18n);
    });
    document.querySelectorAll("[data-i18n-placeholder]").forEach((el) => {
      el.placeholder = t(el.dataset.i18nPlaceholder);
    });
  }

  let callbackSeq = 0;
  let toastTimer = null;
  let currentRules = [];
  let lastStatus = null;
  let lastManaged = [];
  let lastNeighbors = [];
  let ruleStatus = {};

  // ctl.sh replies: first line OK or ERR:<msg>, then optional KEY=VALUE lines
  function parseCtlResult(res) {
    const lines = String(res.stdout || "").split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
    const first = lines[0] || "";
    const out = { ok: res.errno === 0 && first === "OK", err: "", warn: "", status: null };
    if (first.startsWith("ERR:")) out.err = first.slice(4);
    for (const l of lines.slice(1)) {
      if (l.startsWith("WARN=")) out.warn = l.slice(5);
      if (l.startsWith("RULE_STATUS=")) out.status = l.slice(12).split("|");
    }
    if (!out.ok && !out.err) out.err = first || res.stderr || "Error";
    if (/busy/i.test(out.err)) out.err = t("toastBusy");
    return out;
  }

  function scopeText(scope) {
    if (!scope || scope === "inherit") return t("scopeInherit");
    if (scope === "hotspot") return t("scopeHotspot");
    if (scope === "all") return t("scopeAll");
    if (scope.startsWith("iface:")) return scope.slice(6);
    return scope;
  }

  function statusBadge(st) {
    const [, state, ip, iface, ts] = st || [];
    switch (state) {
      case "active":
        return { cls: "badge-ok", text: `${t("stActive")} · ${ip}${iface ? " · " + iface : ""}` };
      case "stale":
        return { cls: "badge-warn", text: `${t("stStale")}${ts ? " · " + t("lastSeen") + " " + ts : ""}` };
      case "filtered":
        return { cls: "badge-danger", text: `${t("stFiltered", iface)} (${ip})` };
      case "seen":
        return { cls: "badge-primary", text: `${t("stSeen")} · ${ip}` };
      case "disabled":
        return { cls: "badge-muted", text: t("stDisabled") };
      default:
        return { cls: "badge-muted", text: t("stWaiting") };
    }
  }

  function toastForSave(host, parsed) {
    if (parsed.warn) return t("toastWriteFailed");
    const st = parsed.status || [];
    if (st[1] === "active") return t("toastSavedActive", host, st[2]);
    if (st[1] === "filtered") return t("toastSavedFiltered", host, st[3]);
    if (st[1] === "disabled") return t("toastDisabledRule", host);
    return t("toastSavedWaiting", host);
  }

  function getKsuBridge() {
    if (typeof window.ksu === "object" && typeof window.ksu.exec === "function") {
      return window.ksu;
    }
    if (typeof ksu === "object" && typeof ksu.exec === "function") {
      return ksu;
    }
    return null;
  }

  function shQuote(str) {
    return "'" + String(str ?? "").replace(/'/g, "'\\''") + "'";
  }

  function execRoot(command, options = {}) {
    return new Promise((resolve, reject) => {
      const bridge = getKsuBridge();
      if (!bridge) {
        reject(new Error(t("envBanner")));
        return;
      }
      callbackSeq += 1;
      const cbName = `__hah_cb_${Date.now()}_${callbackSeq}`;
      window[cbName] = (errno, stdout, stderr) => {
        delete window[cbName];
        resolve({
          errno: Number(errno),
          stdout: String(stdout ?? ""),
          stderr: String(stderr ?? "")
        });
      };
      try {
        bridge.exec(command, JSON.stringify(options), cbName);
      } catch (err) {
        delete window[cbName];
        reject(err);
      }
    });
  }

  async function runCtl(subcmd, args = []) {
    const cmd = ["/system/bin/sh", shQuote(CTL), shQuote(subcmd), ...args.map(shQuote)].join(" ");
    return execRoot(cmd);
  }

  function showConfirm(message, title) {
    return new Promise((resolve) => {
      const modal = document.getElementById("confirmModal");
      document.getElementById("confirmTitle").textContent = title;
      document.getElementById("confirmMessage").textContent = message;
      modal.classList.remove("hidden");

      const okBtn = document.getElementById("btnConfirmOk");
      const cancelBtn = document.getElementById("btnConfirmCancel");
      const backdrop = document.getElementById("confirmBackdrop");

      const cleanup = (val) => {
        modal.classList.add("hidden");
        okBtn.removeEventListener("click", onOk);
        cancelBtn.removeEventListener("click", onCancel);
        backdrop.removeEventListener("click", onCancel);
        resolve(val);
      };
      const onOk = () => cleanup(true);
      const onCancel = () => cleanup(false);

      okBtn.addEventListener("click", onOk);
      cancelBtn.addEventListener("click", onCancel);
      backdrop.addEventListener("click", onCancel);
    });
  }

  function showToast(msg) {
    const bridge = getKsuBridge();
    if (bridge && typeof bridge.toast === "function") {
      try {
        bridge.toast(String(msg));
      } catch (_) {}
    }
    const el = document.getElementById("toast");
    el.textContent = msg;
    el.classList.remove("hidden");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.add("hidden"), 2400);
  }

  function escHtml(str) {
    return String(str ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function parseKv(text) {
    const map = {};
    for (const line of text.split(/\r?\n/)) {
      const idx = line.indexOf("=");
      if (idx > 0) {
        map[line.slice(0, idx).trim()] = line.slice(idx + 1).trim();
      }
    }
    return map;
  }

  function parsePipeRows(text) {
    return text
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter(Boolean)
      .map((l) => l.split("|"));
  }

  function renderStatus(st) {
    lastStatus = st;
    const badge = document.getElementById("statusBadge");
    const running = st.RUNNING === "1";
    const enabled = st.ENABLED === "1";

    if (running && enabled) {
      badge.className = "badge badge-ok";
      badge.textContent = t("running");
    } else if (!enabled) {
      badge.className = "badge badge-warn";
      badge.textContent = t("paused");
    } else {
      badge.className = "badge badge-danger";
      badge.textContent = t("stopped");
    }

    const modeMap = {
      self: t("modeSelf"),
      external: t("modeExternal"),
      readonly: t("modeReadonly")
    };
    document.getElementById("metaHostsMode").textContent = modeMap[st.HOSTS_MODE] || st.HOSTS_MODE || "-";
    document.getElementById("metaManagedCount").textContent = `${st.MANAGED_COUNT || "0"}${t("countUnit") ? " " + t("countUnit") : ""}`;
    document.getElementById("metaHotspotOnly").textContent = st.HOTSPOT_ONLY === "1" ? t("ifaceHotspot") : t("ifaceAll");
    document.getElementById("metaPid").textContent = st.PID || t("none");

    document.getElementById("setEnabled").checked = st.ENABLED === "1";
    document.getElementById("setHotspotOnly").checked = st.HOTSPOT_ONLY === "1";
    document.getElementById("setReachableLive").checked = st.ONLY_REACHABLE_LIVE === "1";
    document.getElementById("setPollInterval").value = st.POLL_INTERVAL || "15";
    document.getElementById("setIfaceAllow").value = st.IFACE_ALLOW || "";
  }

  function renderManaged(rows) {
    lastManaged = rows;
    const box = document.getElementById("managedList");
    if (!rows.length) {
      box.innerHTML = `<div class="empty-tip">${escHtml(t("emptyManaged"))}</div>`;
      return;
    }
    box.innerHTML = rows
      .map(([host, ip, iface, mac, ts, status]) => {
        const st = status || "active";
        const badge =
          st === "active"
            ? `<span class="badge badge-ok">${escHtml(t("activeTag"))}</span>`
            : st === "pending"
              ? `<span class="badge badge-warn">${escHtml(t("stPending"))}</span>`
              : `<span class="badge badge-warn">${escHtml(t("stStale"))}</span>`;
        return `
        <div class="item-card${st === "stale" ? " is-stale" : ""}">
          <div class="item-top">
            <span class="item-title mono">${escHtml(host)} → ${escHtml(ip)}</span>
            ${badge}
          </div>
          <div class="item-sub">
            ${iface ? `<span>${escHtml(t("ifaceLabel"))}: <b class="mono">${escHtml(iface)}</b></span>` : ""}
            ${mac ? `<span>MAC: <b class="mono">${escHtml(mac)}</b></span>` : ""}
            ${ts ? `<span>${escHtml(st === "stale" ? t("lastSeen") : t("updatedLabel"))}: ${escHtml(ts)}</span>` : ""}
          </div>
        </div>
      `;
      })
      .join("");
  }

  function renderRules(rows) {
    currentRules = rows;
    const box = document.getElementById("rulesList");
    if (!rows.length) {
      box.innerHTML = `<div class="empty-tip">${escHtml(t("emptyRules"))}</div>`;
      return;
    }
    box.innerHTML = rows
      .map(([enabled, host, suffix, mac, note, scope], idx) => {
        const isOn = enabled === "1";
        const tags = [];
        if (suffix) tags.push(`${escHtml(t("suffixLabel"))}: <b class="mono">${escHtml(suffix)}</b>`);
        if (mac) tags.push(`MAC: <b class="mono">${escHtml(mac)}</b>`);
        tags.push(`${escHtml(t("scopeLabel"))}: <b class="mono">${escHtml(scopeText(scope))}</b>`);
        const sb = statusBadge(ruleStatus[host] || (isOn ? null : [host, "disabled"]));
        return `
          <div class="item-card">
            <div class="item-top">
              <div>
                <span class="item-title mono">${escHtml(host)}</span>
                ${note ? `<span class="hint"> · ${escHtml(note)}</span>` : ""}
              </div>
              <input type="checkbox" class="switch-input rule-toggle" data-host="${escHtml(host)}" ${isOn ? "checked" : ""} />
            </div>
            <div class="item-sub">
              ${tags.map((item) => `<span>${item}</span>`).join("")}
            </div>
            <div class="rule-status"><span class="badge ${sb.cls}">${escHtml(sb.text)}</span></div>
            <div class="item-actions">
              <button class="btn btn-sm btn-secondary rule-edit" data-idx="${idx}">${escHtml(t("edit"))}</button>
              <button class="btn btn-sm btn-danger-outline rule-del" data-host="${escHtml(host)}">${escHtml(t("del"))}</button>
            </div>
          </div>
        `;
      })
      .join("");

    box.querySelectorAll(".rule-toggle").forEach((el) => {
      el.addEventListener("change", async () => {
        const host = el.dataset.host;
        const val = el.checked ? "1" : "0";
        const res = await runCtl("toggle-rule", [host, val]);
        const parsed = parseCtlResult(res);
        if (parsed.ok) {
          showToast(parsed.warn ? t("toastWriteFailed") : val === "1" ? t("toastEnabledRule", host) : t("toastDisabledRule", host));
          await refreshOverview();
        } else {
          showToast(parsed.err);
          el.checked = !el.checked;
        }
      });
    });

    box.querySelectorAll(".rule-edit").forEach((el) => {
      el.addEventListener("click", () => {
        const row = currentRules[Number(el.dataset.idx)];
        if (row) {
          openRuleModal({
            oldHost: row[1],
            enabled: row[0] === "1",
            host: row[1],
            suffix: row[2] || "",
            mac: row[3] || "",
            note: row[4] || "",
            scope: row[5] || "inherit"
          });
        }
      });
    });

    box.querySelectorAll(".rule-del").forEach((el) => {
      el.addEventListener("click", async () => {
        const host = el.dataset.host;
        if (!(await showConfirm(t("delConfirmMsg", host), t("delConfirmTitle")))) return;
        const res = await runCtl("delete-rule", [host]);
        const parsed = parseCtlResult(res);
        if (parsed.ok) {
          showToast(parsed.warn ? t("toastWriteFailed") : t("toastDeletedRule", host));
          await refreshOverview();
        } else {
          showToast(parsed.err);
        }
      });
    });
  }

  function renderNeighbors(rows) {
    lastNeighbors = rows;
    const box = document.getElementById("neighborsList");
    if (!rows.length) {
      box.innerHTML = `<div class="empty-tip">${escHtml(t("emptyDevices"))}</div>`;
      return;
    }

    rows.sort((a, b) => {
      const hotDiff = Number(b[4] === "1") - Number(a[4] === "1");
      if (hotDiff !== 0) return hotDiff;
      return Number(b[3] === "REACHABLE") - Number(a[3] === "REACHABLE");
    });

    box.innerHTML = rows
      .map(([ip, iface, mac, state, isHot], idx) => {
        const stateClass = state === "REACHABLE" || state === "PERMANENT" ? "badge-ok" : "badge-muted";
        return `
          <div class="item-card">
            <div class="item-top">
              <span class="item-title mono">${escHtml(ip)}</span>
              <div class="inline-actions">
                ${isHot === "1" ? `<span class="badge badge-primary">${escHtml(t("hotspotTag"))}</span>` : `<span class="badge badge-muted">${escHtml(t("normalNetTag"))}</span>`}
                <span class="badge ${stateClass}">${escHtml(state)}</span>
              </div>
            </div>
            <div class="item-sub">
              <span>${escHtml(t("ifaceLabel"))}: <b class="mono">${escHtml(iface)}</b></span>
              <span>MAC: <b class="mono">${escHtml(mac || t("unknown"))}</b></span>
            </div>
            <div class="item-actions">
              <button class="btn btn-sm btn-primary btn-import-dev" data-idx="${idx}">${escHtml(t("importBtn"))}</button>
            </div>
          </div>
        `;
      })
      .join("");

    box.querySelectorAll(".btn-import-dev").forEach((btn) => {
      btn.addEventListener("click", () => {
        const [ip, iface, mac, , isHot] = rows[Number(btn.dataset.idx)];
        const suffix = "." + ip.split(".").pop();
        openRuleModal({
          oldHost: "",
          enabled: true,
          host: "",
          suffix: mac ? "" : suffix,
          mac: mac || "",
          note: t("importedNote", iface),
          scope: isHot === "1" ? "inherit" : `iface:${iface}`
        });
      });
    });
  }

  function openRuleModal(data = {}) {
    const modal = document.getElementById("ruleModal");
    document.getElementById("modalTitle").textContent = data.oldHost ? `${t("modalEdit")}${data.oldHost}` : t("modalAdd");
    document.getElementById("ruleOldHost").value = data.oldHost || "";
    document.getElementById("ruleHost").value = data.host || "";
    document.getElementById("ruleSuffix").value = data.suffix || "";
    document.getElementById("ruleMac").value = data.mac || "";
    document.getElementById("ruleNote").value = data.note || "";
    document.getElementById("ruleEnabled").checked = data.enabled !== false;
    const scope = data.scope || "inherit";
    const sel = document.getElementById("ruleScope");
    const ifaceInput = document.getElementById("ruleScopeIface");
    if (scope.startsWith("iface:")) {
      sel.value = "iface";
      ifaceInput.value = scope.slice(6);
    } else {
      sel.value = ["inherit", "hotspot", "all"].includes(scope) ? scope : "inherit";
      ifaceInput.value = "";
    }
    updateScopeUi();
    document.getElementById("modalError").classList.add("hidden");
    modal.classList.remove("hidden");
  }

  function updateScopeUi() {
    const sel = document.getElementById("ruleScope").value;
    document.getElementById("ruleScopeIface").classList.toggle("hidden", sel !== "iface");
    const tip = document.getElementById("ruleScopeTip");
    const suffix = document.getElementById("ruleSuffix").value.trim();
    const mac = document.getElementById("ruleMac").value.trim();
    const wide = sel === "all" || (sel === "inherit" && lastStatus && lastStatus.HOTSPOT_ONLY === "0");
    tip.textContent = wide && suffix && !mac ? t("scopeWideWarn") : t("formScopeTip");
  }

  function closeRuleModal() {
    document.getElementById("ruleModal").classList.add("hidden");
  }

  async function refreshOverview() {
    try {
      const [stRes, mgRes, rlRes, rsRes] = await Promise.all([
        runCtl("status"),
        runCtl("list-managed"),
        runCtl("list-rules"),
        runCtl("rule-status")
      ]);
      if (stRes.errno === 0) renderStatus(parseKv(stRes.stdout));
      if (mgRes.errno === 0) renderManaged(parsePipeRows(mgRes.stdout));
      if (rsRes.errno === 0) {
        ruleStatus = {};
        for (const row of parsePipeRows(rsRes.stdout)) ruleStatus[row[0]] = row;
      }
      if (rlRes.errno === 0) renderRules(parsePipeRows(rlRes.stdout));
    } catch (err) {
      showToast(err.message || "Error");
    }
  }

  async function refreshNeighbors() {
    const box = document.getElementById("neighborsList");
    box.innerHTML = `<div class="empty-tip">${escHtml(t("scanning"))}</div>`;
    try {
      const res = await runCtl("list-neighbors");
      if (res.errno === 0) {
        renderNeighbors(parsePipeRows(res.stdout));
      } else {
        box.innerHTML = `<div class="empty-tip">${escHtml(res.stderr || "Error")}</div>`;
      }
    } catch (err) {
      box.innerHTML = `<div class="empty-tip">${escHtml(err.message)}</div>`;
    }
  }

  async function refreshLogs() {
    const el = document.getElementById("logsBox");
    try {
      const res = await runCtl("logs");
      el.textContent = res.stdout.trim() || t("noLogs");
      el.scrollTop = el.scrollHeight;
    } catch (err) {
      el.textContent = err.message;
    }
  }

  function bindEvents() {
    document.getElementById("btnLang").addEventListener("click", () => {
      lang = lang === "zh" ? "en" : "zh";
      try {
        localStorage.setItem("hah_lang", lang);
      } catch (_) {}
      applyStaticI18n();
      if (lastStatus) renderStatus(lastStatus);
      renderManaged(lastManaged);
      renderRules(currentRules);
      if (lastNeighbors.length) renderNeighbors(lastNeighbors);
    });

    document.querySelectorAll(".tab").forEach((btn) => {
      btn.addEventListener("click", async () => {
        const target = btn.dataset.tab;
        document.querySelectorAll(".tab").forEach((item) => item.classList.toggle("active", item === btn));
        document.querySelectorAll(".tab-panel").forEach((p) => p.classList.toggle("active", p.id === `tab-${target}`));
        if (target === "devices") await refreshNeighbors();
        if (target === "settings") await refreshLogs();
      });
    });

    document.getElementById("btnRefreshAll").addEventListener("click", async () => {
      await refreshOverview();
      showToast(t("toastRefreshed"));
    });

    document.getElementById("btnSyncNow").addEventListener("click", async (e) => {
      const btn = e.currentTarget;
      btn.disabled = true;
      try {
        const res = await runCtl("sync");
        const parsed = parseCtlResult(res);
        if (parsed.ok) {
          showToast(t("toastSynced"));
          await refreshOverview();
        } else {
          showToast(parsed.err);
        }
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById("btnRestart").addEventListener("click", async (e) => {
      const btn = e.currentTarget;
      btn.disabled = true;
      try {
        const res = await runCtl("restart");
        if (res.errno === 0) {
          showToast(t("toastRestarted"));
          await refreshOverview();
        } else {
          showToast(res.stderr || "Error");
        }
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById("btnCleanHosts").addEventListener("click", async () => {
      if (!(await showConfirm(t("cleanConfirmMsg"), t("cleanConfirmTitle")))) return;
      const res = await runCtl("clean");
      const parsed = parseCtlResult(res);
      if (parsed.ok) {
        showToast(t("toastCleaned"));
        await refreshOverview();
      } else {
        showToast(parsed.err);
      }
    });

    document.getElementById("btnAddRule").addEventListener("click", () => openRuleModal());
    document.getElementById("btnCloseModal").addEventListener("click", closeRuleModal);
    document.getElementById("btnCancelModal").addEventListener("click", closeRuleModal);
    document.getElementById("modalBackdrop").addEventListener("click", closeRuleModal);
    document.getElementById("ruleScope").addEventListener("change", updateScopeUi);
    document.getElementById("ruleSuffix").addEventListener("input", updateScopeUi);
    document.getElementById("ruleMac").addEventListener("input", updateScopeUi);

    document.getElementById("ruleForm").addEventListener("submit", async (e) => {
      e.preventDefault();
      const errBox = document.getElementById("modalError");
      errBox.classList.add("hidden");

      const oldHost = document.getElementById("ruleOldHost").value.trim();
      const host = document.getElementById("ruleHost").value.trim();
      const suffix = document.getElementById("ruleSuffix").value.trim();
      const mac = document.getElementById("ruleMac").value.trim();
      const note = document.getElementById("ruleNote").value.trim();
      const enabled = document.getElementById("ruleEnabled").checked ? "1" : "0";

      if (!host) {
        errBox.textContent = t("errNoHost");
        errBox.classList.remove("hidden");
        return;
      }
      if (!suffix && !mac) {
        errBox.textContent = t("errNoMatcher");
        errBox.classList.remove("hidden");
        return;
      }
      const scopeSel = document.getElementById("ruleScope").value;
      let scope = scopeSel;
      if (scopeSel === "iface") {
        const ifaces = document.getElementById("ruleScopeIface").value.trim();
        if (!ifaces) {
          errBox.textContent = t("errNoScopeIface");
          errBox.classList.remove("hidden");
          return;
        }
        scope = `iface:${ifaces}`;
      }

      const res = await runCtl("save-rule", [oldHost, enabled, host, suffix, mac, note, scope]);
      const parsed = parseCtlResult(res);
      if (parsed.ok) {
        closeRuleModal();
        showToast(toastForSave(host, parsed));
        await refreshOverview();
      } else {
        errBox.textContent = parsed.err;
        errBox.classList.remove("hidden");
      }
    });

    document.getElementById("btnReloadDevices").addEventListener("click", refreshNeighbors);

    document.getElementById("btnSaveSettings").addEventListener("click", async (e) => {
      const btn = e.currentTarget;
      btn.disabled = true;
      try {
        const enabled = document.getElementById("setEnabled").checked ? "1" : "0";
        const hotOnly = document.getElementById("setHotspotOnly").checked ? "1" : "0";
        const reachLive = document.getElementById("setReachableLive").checked ? "1" : "0";
        const poll = document.getElementById("setPollInterval").value.trim() || "15";
        const allow = document.getElementById("setIfaceAllow").value.trim();

        const res = await runCtl("save-settings", [enabled, hotOnly, reachLive, poll, allow]);
        const parsed = parseCtlResult(res);
        if (parsed.ok) {
          showToast(parsed.warn ? t("toastWriteFailed") : t("toastSettingsSaved"));
          await refreshOverview();
          await refreshLogs();
        } else {
          showToast(parsed.err);
        }
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById("btnReloadLogs").addEventListener("click", refreshLogs);
    document.getElementById("btnClearLogs").addEventListener("click", async () => {
      await runCtl("clear-logs");
      await refreshLogs();
      showToast(t("toastLogsCleared"));
    });
  }

  async function init() {
    applyStaticI18n();
    bindEvents();
    if (!getKsuBridge()) {
      document.getElementById("envBanner").classList.remove("hidden");
      return;
    }
    await refreshOverview();
  }

  document.addEventListener("DOMContentLoaded", init);
})();
