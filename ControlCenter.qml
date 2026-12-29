import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "components"
import "pages"
import "ControlCenterModel.js" as Model
import "i18n.js" as I18n

Panel {
  id: root
  moduleName: "trikoo.control-center"
  ipcTarget: "trikoo.control-center"
  manageIpc: false

  // --- Localization ---
  readonly property string systemLocale: {
    var candidates = [Quickshell.env("LC_ALL"), Quickshell.env("LC_MESSAGES"), Quickshell.env("LANG")]
    for (var i = 0; i < candidates.length; i++) {
      if (candidates[i] && String(candidates[i]).trim() !== "") return String(candidates[i])
    }
    return String(Qt.locale().name || "")
  }
  readonly property string language: I18n.resolveLanguage(setting("language", "auto"), systemLocale)

  function tr(key, a, b, c, d) {
    var current = language
    return I18n.tr(current, key, a, b, c, d)
  }

  function powerLabel(name) {
    var key = Model.profileKey(name)
    if (key === "power-saver" || key === "balanced" || key === "performance") return tr("power." + key)
    var raw = String(name || "")
    return raw ? raw.charAt(0).toUpperCase() + raw.slice(1) : tr("power.balanced")
  }

  // --- Unified Design System Tokens ---
  QtObject {
    id: themeTokens
    readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.popups.text
    readonly property color bg: Commons.Color.popups.background
    readonly property color accent: Commons.Color.accent
    readonly property color secondaryAccent: Qt.hsla(
      ((accent.hslHue >= 0 ? accent.hslHue : 0.58) + 0.84) % 1.0,
      Math.max(0.55, Math.min(0.88, accent.hslSaturation > 0 ? accent.hslSaturation : 0.72)),
      Math.max(0.56, Math.min(0.74, accent.hslLightness > 0 ? accent.hslLightness : 0.64)),
      1.0
    )
    readonly property color urgent: Commons.Color.urgent
    readonly property color dimFg: Qt.rgba(fg.r, fg.g, fg.b, 0.58)
    readonly property color subtleFg: Qt.rgba(fg.r, fg.g, fg.b, 0.38)
    readonly property color cardFill: Qt.rgba(fg.r, fg.g, fg.b, 0.045)
    readonly property color cardHoverFill: Qt.rgba(fg.r, fg.g, fg.b, 0.09)
    readonly property color cardActiveFill: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
    readonly property color cardBorder: Qt.rgba(fg.r, fg.g, fg.b, 0.14)
    readonly property color cardHoverBorder: Qt.rgba(accent.r, accent.g, accent.b, 0.42)
    readonly property color badgeOnFill: accent
    readonly property color badgeOnText: Commons.Color.popups.background
    readonly property color badgeOffFill: Qt.rgba(fg.r, fg.g, fg.b, 0.10)
    readonly property color badgeOffText: Qt.rgba(fg.r, fg.g, fg.b, 0.85)
    readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
    readonly property string uiFontFamily: "Inter, Noto Sans, Liberation Sans, sans-serif"
    readonly property int radius: Math.max(0, Style.cornerRadius)
  }

  // --- Navigation state (Chrome-style Back/Forward history) ---
  // "main" | "wifi" | "wifi-detail" | "bluetooth" | "localsend" | "audio" | "display" | "display-hdr" | "system"
  property string currentPage: "main"

  // Max height available to a sub-page's Flickable body so long pages (e.g.
  // Customize) use the full window height instead of a fixed 560px cap.
  readonly property real subPageMaxHeight: {
    var avail = panel.availableCardHeight > 0 ? panel.availableCardHeight : Style.space(780)
    var total = Math.max(Style.space(160), avail - panel.verticalContentInset)
    var chrome = subPageHeader.height + subPageSeparator.height + subPageColumn.spacing * 2
    return Math.max(Style.space(200), total - chrome)
  }
  property string _prevPage: "main"
  property int navDirection: 1
  property var navBackStack: []
  property var navForwardStack: []

  function currentNavEntry() {
    return {
      page: currentPage,
      wifiSsid: currentPage === "wifi-detail" ? wifiDetailSsid : ""
    }
  }

  function applyNavEntry(entry) {
    if (!entry || !entry.page) return
    var target = String(entry.page)
    if (target === "wifi-detail" && entry.wifiSsid) {
      wifiDetailSsid = String(entry.wifiSsid)
      if (!wifiDetail || wifiDetail.ssid !== wifiDetailSsid) {
        wifiDetail = ({ ssid: wifiDetailSsid })
      }
      currentPage = "wifi-detail"
      if (wifiDetailProc.running) wifiDetailProc.running = false
      wifiDetailProc.command = ["/usr/bin/python3", root.wifiInfoScript, "inspect", wifiDetailSsid]
      wifiDetailProc.running = true
    } else {
      currentPage = target
    }
  }

  function navigateTo(page, opts) {
    var target = String(page || "main")
    var ssid = opts && opts.wifiSsid ? String(opts.wifiSsid) : ""
    if (target === currentPage && (target !== "wifi-detail" || ssid === wifiDetailSsid)) return
    navDirection = 1
    var back = navBackStack.slice()
    back.push(currentNavEntry())
    if (back.length > 24) back.shift()
    navBackStack = back
    navForwardStack = []
    applyNavEntry({ page: target, wifiSsid: ssid })
  }

  function navigateBack() {
    navDirection = -1
    if (navBackStack.length > 0) {
      var back = navBackStack.slice()
      var prev = back.pop()
      var fwd = navForwardStack.slice()
      fwd.push(currentNavEntry())
      if (fwd.length > 24) fwd.shift()
      navBackStack = back
      navForwardStack = fwd
      applyNavEntry(prev)
      return true
    }
    if (currentPage === "wifi-detail") {
      var f1 = navForwardStack.slice()
      f1.push(currentNavEntry())
      navForwardStack = f1
      currentPage = "wifi"
      return true
    }
    if (currentPage === "display-hdr") {
      var f2 = navForwardStack.slice()
      f2.push(currentNavEntry())
      navForwardStack = f2
      currentPage = "display"
      return true
    }
    if (currentPage !== "main") {
      var f3 = navForwardStack.slice()
      f3.push(currentNavEntry())
      navForwardStack = f3
      currentPage = "main"
      return true
    }
    return false
  }

  function navigateForward() {
    if (navForwardStack.length === 0) return false
    navDirection = 1
    var fwd = navForwardStack.slice()
    var next = fwd.pop()
    var back = navBackStack.slice()
    back.push(currentNavEntry())
    if (back.length > 24) back.shift()
    navForwardStack = fwd
    navBackStack = back
    applyNavEntry(next)
    return true
  }

  function resetNavHistory() {
    navBackStack = []
    navForwardStack = []
  }

  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string pluginDir: {
    var u = String(Qt.resolvedUrl(".") || "").replace(/^(?:file|qs):\/\//, "").replace(/\/$/, "")
    return u.indexOf("/") === 0 ? u : (homeDir + "/.config/omarchy/plugins/trikoo.control-center")
  }

  // =========================================================================
  // PERSISTENT CONTROL CENTER LAYOUT & PREFERENCES (~/.config/omarchy/control-center.json)
  // =========================================================================
  readonly property string layoutConfigPath: homeDir + "/.config/omarchy/control-center.json"
  readonly property var defaultSectionOrder: ["bento", "system", "display", "sound", "media", "weather", "calendar", "focus", "miniwidgets", "devices", "battery", "timer", "obsidian", "todoist", "updates", "docker", "homeassistant", "tailscale", "clipboard", "actions"]

  function defaultLayoutConfig() {
    return {
      version: 1,
      order: ["bento", "system", "display", "sound", "media", "weather", "calendar", "focus", "miniwidgets", "devices", "battery", "timer", "obsidian", "todoist", "updates", "docker", "homeassistant", "tailscale", "clipboard", "actions"],
      sections: {
        bento: true,
        system: true,
        display: true,
        sound: true,
        media: true,
        actions: true,
        weather: true,
        calendar: true,
        focus: true,
        miniwidgets: true,
        devices: true,
        battery: true,
        timer: true,
        obsidian: true,
        todoist: true,
        updates: true,
        docker: true,
        homeassistant: true,
        tailscale: true,
        clipboard: true
      },
      tiles: {
        wifi: true,
        bluetooth: true,
        localsend: false,
        dnd: true,
        nightlight: true,
        stayawake: true,
        screenshot: true,
        record: true,
        style: true,
        lock: true,
        bitwarden: true
      },
      keyboardShortcuts: true,
      pauseOtherPlayers: true,
      weatherLocation: "",
      obsidianInbox: "~/gdrive/notes/inbox.md",
      haEntities: "",
      timerFocusMin: 25,
      timerShortMin: 5,
      timerLongMin: 15
    }
  }

  function normalizeLayoutConfig(raw) {
    var def = defaultLayoutConfig()
    if (!raw || typeof raw !== "object") return def
    var orderIn = Array.isArray(raw.order) ? raw.order : []
    var orderOut = []
    var seen = ({})
    for (var i = 0; i < orderIn.length; i++) {
      var k = String(orderIn[i])
      if (def.sections.hasOwnProperty(k) && !seen[k]) {
        seen[k] = true
        orderOut.push(k)
      }
    }
    for (var j = 0; j < def.order.length; j++) {
      var dk = def.order[j]
      if (!seen[dk]) {
        seen[dk] = true
        var actIdx = orderOut.indexOf("actions")
        if (actIdx >= 0) orderOut.splice(actIdx, 0, dk)
        else orderOut.push(dk)
      }
    }
    var secs = Object.assign({}, def.sections)
    if (raw.sections && typeof raw.sections === "object") {
      for (var sk in def.sections) {
        if (raw.sections[sk] !== undefined) secs[sk] = !!raw.sections[sk]
      }
    }
    var tiles = Object.assign({}, def.tiles)
    if (raw.tiles && typeof raw.tiles === "object") {
      for (var tk in def.tiles) {
        if (raw.tiles[tk] !== undefined) tiles[tk] = !!raw.tiles[tk]
      }
    }
    function clampInt(v, fallback, lo, hi) {
      var n = parseInt(v, 10)
      if (!isFinite(n)) n = fallback
      return Math.max(lo, Math.min(hi, n))
    }
    return {
      version: 1,
      order: orderOut,
      sections: secs,
      tiles: tiles,
      keyboardShortcuts: raw.keyboardShortcuts !== undefined ? !!raw.keyboardShortcuts : true,
      pauseOtherPlayers: raw.pauseOtherPlayers !== undefined ? !!raw.pauseOtherPlayers : true,
      weatherLocation: typeof raw.weatherLocation === "string" ? raw.weatherLocation : "",
      obsidianInbox: typeof raw.obsidianInbox === "string" && raw.obsidianInbox.trim() !== "" ? raw.obsidianInbox : def.obsidianInbox,
      haEntities: typeof raw.haEntities === "string" ? raw.haEntities : "",
      timerFocusMin: clampInt(raw.timerFocusMin, def.timerFocusMin, 1, 180),
      timerShortMin: clampInt(raw.timerShortMin, def.timerShortMin, 1, 180),
      timerLongMin: clampInt(raw.timerLongMin, def.timerLongMin, 1, 180)
    }
  }

  FileView {
    id: layoutConfigFile
    path: root.layoutConfigPath
    blockLoading: true
    watchChanges: false
    printErrors: false
  }

  readonly property var defaultLayoutCfg: defaultLayoutConfig()
  property var layoutConfig: {
    try {
      var txt = layoutConfigFile.text()
      if (txt && String(txt).trim() !== "") return normalizeLayoutConfig(JSON.parse(txt))
    } catch (e) {}
    return defaultLayoutCfg
  }

  readonly property var layoutOrder: layoutConfig && Array.isArray(layoutConfig.order) ? layoutConfig.order : defaultSectionOrder
  readonly property bool keyboardShortcutsEnabled: layoutConfig ? layoutConfig.keyboardShortcuts !== false : true
  readonly property bool pauseOtherPlayersEnabled: layoutConfig ? layoutConfig.pauseOtherPlayers !== false : true
  property bool customizeResetArmed: false

  Timer {
    id: resetArmTimer
    interval: 3000
    repeat: false
    onTriggered: root.customizeResetArmed = false
  }

  function isSectionEnabled(key) {
    if (!layoutConfig || !layoutConfig.sections) return true
    return layoutConfig.sections[key] !== false
  }

  function tileVisible(key) {
    if (!layoutConfig || !layoutConfig.tiles) return true
    return layoutConfig.tiles[key] !== false
  }

  function persistLayoutConfig(cfg) {
    var clean = normalizeLayoutConfig(cfg)
    layoutConfig = clean
    var payload = JSON.stringify(clean, null, 2)
    Quickshell.execDetached([
      "/usr/bin/python3", "-c",
      "import os, sys, tempfile\np = sys.argv[1]; d = os.path.dirname(p); os.makedirs(d, exist_ok=True)\nfd, tmp = tempfile.mkstemp(dir=d, prefix='.cc-')\ntry:\n  with os.fdopen(fd, 'wb') as f:\n    f.write(sys.argv[2].encode('utf-8'))\n    f.flush(); os.fsync(f.fileno())\n  os.replace(tmp, p)\nexcept Exception:\n  try: os.unlink(tmp)\n  except OSError: pass\n  raise",
      root.layoutConfigPath,
      payload
    ])
  }

  function setSectionVisible(key, vis) {
    var next = normalizeLayoutConfig(layoutConfig)
    next.sections[String(key)] = !!vis
    persistLayoutConfig(next)
  }

  function moveSection(fromIdx, toIdx) {
    var next = normalizeLayoutConfig(layoutConfig)
    var arr = next.order.slice()
    if (fromIdx < 0 || fromIdx >= arr.length || toIdx < 0 || toIdx >= arr.length || fromIdx === toIdx) return
    var moved = arr.splice(fromIdx, 1)[0]
    arr.splice(toIdx, 0, moved)
    next.order = arr
    persistLayoutConfig(next)
  }

  function setSectionOrder(order) {
    if (!Array.isArray(order)) return
    var next = normalizeLayoutConfig(layoutConfig)
    next.order = order.slice()
    persistLayoutConfig(next)
  }

  function setTileVisible(key, vis) {
    var next = normalizeLayoutConfig(layoutConfig)
    next.tiles[String(key)] = !!vis
    persistLayoutConfig(next)
  }

  function setLayoutPref(key, val) {
    var next = normalizeLayoutConfig(layoutConfig)
    next[String(key)] = val
    persistLayoutConfig(next)
    if (String(key) === "weatherLocation") {
      root.weatherUpdatedAt = 0
      if (root.opened) root.refreshWeather(true)
    }
  }

  function handleCustomizeResetClick() {
    if (!customizeResetArmed) {
      customizeResetArmed = true
      resetArmTimer.restart()
      return
    }
    customizeResetArmed = false
    resetArmTimer.stop()
    persistLayoutConfig(defaultLayoutConfig())
  }

  // =========================================================================
  // EXTRA WIDGETS STATE (weather, calendar, focus, timer, obsidian, todoist,
  // updates, docker, home assistant, tailscale, clipboard, devices)
  // =========================================================================
  property bool widgetTextInputFocused: false

  // --- Weather (wttr.in) ---
  property var weatherData: null
  property bool weatherLoading: false
  property string weatherError: ""
  property double weatherUpdatedAt: 0

  function weatherGlyph(code) {
    var c = String(code || "")
    if (c === "113") return String.fromCodePoint(0xF0599)
    if (c === "116") return String.fromCodePoint(0xF0595)
    if (c === "119" || c === "122") return String.fromCodePoint(0xF0590)
    if (c === "143" || c === "248" || c === "260") return String.fromCodePoint(0xF0591)
    if (c === "200" || c === "386" || c === "389" || c === "392" || c === "395") return String.fromCodePoint(0xF0593)
    if (c === "179" || c === "227" || c === "230" || c === "323" || c === "326" || c === "329" || c === "332" || c === "335" || c === "338" || c === "368" || c === "371" || c === "362" || c === "365") return String.fromCodePoint(0xF0598)
    if (c === "176" || c === "263" || c === "266" || c === "281" || c === "284" || c === "293" || c === "296") return String.fromCodePoint(0xF0597)
    if (c === "299" || c === "302" || c === "305" || c === "308" || c === "353" || c === "356" || c === "359") return String.fromCodePoint(0xF0596)
    if (c === "311" || c === "314" || c === "317" || c === "320" || c === "350") return String.fromCodePoint(0xF067F)
    return String.fromCodePoint(0xF0595)
  }

  function applyWeatherJson(raw) {
    try {
      var d = JSON.parse(String(raw || "{}"))
      var cc = d && d.current_condition && d.current_condition[0]
      if (!cc) throw new Error("no current_condition")
      var area = d.nearest_area && d.nearest_area[0]
      var locName = area && area.areaName && area.areaName[0] ? String(area.areaName[0].value || "") : ""
      var day = d.weather && d.weather[0] ? d.weather[0] : null
      root.weatherData = {
        temp: Math.round(Number(cc.temp_C || 0)),
        feels: Math.round(Number(cc.FeelsLikeC || 0)),
        desc: cc.weatherDesc && cc.weatherDesc[0] ? String(cc.weatherDesc[0].value || "") : "",
        code: String(cc.weatherCode || ""),
        humidity: Math.round(Number(cc.humidity || 0)),
        wind: Math.round(Number(cc.windspeedKmph || 0)),
        location: locName,
        high: day && day.maxtempC !== undefined ? Math.round(Number(day.maxtempC)) : null,
        low: day && day.mintempC !== undefined ? Math.round(Number(day.mintempC)) : null
      }
      root.weatherError = ""
      root.weatherUpdatedAt = Date.now()
    } catch (e) {
      if (!root.weatherData) root.weatherError = "unavailable"
    }
  }

  function refreshWeather(force) {
    if (weatherProc.running) return
    var now = Date.now()
    if (!force && root.weatherUpdatedAt > 0 && (now - root.weatherUpdatedAt) < 10 * 60 * 1000) return
    root.weatherLoading = true
    root.weatherError = ""
    var loc = String(root.layoutConfig && root.layoutConfig.weatherLocation ? root.layoutConfig.weatherLocation : "").trim()
    var url = "https://wttr.in/" + (loc ? encodeURIComponent(loc) : "") + "?format=j1"
    weatherProc.command = ["curl", "-fsS", "--max-time", "12", url]
    weatherProc.running = true
  }

  // --- Battery helper ---
  function batteryGlyph(percent, charging) {
    if (charging) return String.fromCodePoint(0xF0084)
    var p = Number(percent || 0)
    if (p >= 90) return String.fromCodePoint(0xF0082)
    if (p >= 80) return String.fromCodePoint(0xF0081)
    if (p >= 70) return String.fromCodePoint(0xF0080)
    if (p >= 60) return String.fromCodePoint(0xF007F)
    if (p >= 50) return String.fromCodePoint(0xF007E)
    if (p >= 40) return String.fromCodePoint(0xF007D)
    if (p >= 30) return String.fromCodePoint(0xF007C)
    if (p >= 20) return String.fromCodePoint(0xF007B)
    if (p >= 10) return String.fromCodePoint(0xF007A)
    return String.fromCodePoint(0xF008E)
  }

  // --- Focus profiles (combined DND + Night Light + Stay Awake) ---
  readonly property var focusProfiles: [
    { key: "off", label: root.tr("focus.off"), icon: String.fromCodePoint(0xF0156), dnd: false, nightlight: false, stayAwake: false },
    { key: "work", label: root.tr("focus.work"), icon: String.fromCodePoint(0xF13AB), dnd: true, nightlight: true, stayAwake: false },
    { key: "call", label: root.tr("focus.call"), icon: String.fromCodePoint(0xF02CB), dnd: true, nightlight: false, stayAwake: true },
    { key: "stream", label: root.tr("focus.stream"), icon: String.fromCodePoint(0xF040A), dnd: false, nightlight: false, stayAwake: true }
  ]

  readonly property string activeFocusProfile: {
    for (var i = 0; i < focusProfiles.length; i++) {
      var p = focusProfiles[i]
      if (root.dndEnabled === p.dnd && root.nightlightEnabled === p.nightlight && root.stayAwake === p.stayAwake) return p.key
    }
    return ""
  }

  function setFocusProfile(key) {
    var chosen = null
    for (var i = 0; i < focusProfiles.length; i++) {
      if (focusProfiles[i].key === key) { chosen = focusProfiles[i]; break }
    }
    if (!chosen) return
    if (root.dndEnabled !== chosen.dnd) root.toggleDnd()
    if (root.nightlightEnabled !== chosen.nightlight) root.toggleNightlight()
    if (root.stayAwake !== chosen.stayAwake) root.toggleStayAwake()
  }

  // --- Timer / Pomodoro ---
  property string timerPreset: "focus"
  property int timerRemaining: 1500
  property int timerTotal: 1500
  property bool timerRunning: false
  property double timerEndAt: 0
  property var timerHistory: []

  function timerPresetMinutes(val) {
    var cfg = root.layoutConfig || ({})
    if (val === "focus") return Math.max(1, Math.min(180, parseInt(cfg.timerFocusMin, 10) || 25))
    if (val === "short") return Math.max(1, Math.min(180, parseInt(cfg.timerShortMin, 10) || 5))
    return Math.max(1, Math.min(180, parseInt(cfg.timerLongMin, 10) || 15))
  }

  function timerPresetSeconds(val) {
    return timerPresetMinutes(val) * 60
  }

  readonly property var timerPresetItems: [
    { label: root.tr("timer.focus"), value: "focus", seconds: root.timerPresetMinutes("focus") * 60, icon: String.fromCodePoint(0xF13AB) },
    { label: root.tr("timer.short"), value: "short", seconds: root.timerPresetMinutes("short") * 60, icon: String.fromCodePoint(0xF051B) },
    { label: root.tr("timer.long"), value: "long", seconds: root.timerPresetMinutes("long") * 60, icon: String.fromCodePoint(0xF051F) }
  ]

  function timerPresetLabel(val) {
    var items = root.timerPresetItems
    for (var i = 0; i < items.length; i++) {
      if (items[i].value === val) return items[i].label
    }
    return val
  }

  function timerSelectPreset(val) {
    var secs = root.timerPresetSeconds(val)
    root.timerPreset = String(val)
    root.timerRunning = false
    root.timerEndAt = 0
    root.timerTotal = secs
    root.timerRemaining = secs
  }

  function timerAdjustPreset(delta) {
    var cur = Math.round(root.timerPresetSeconds(root.timerPreset) / 60)
    var next = Math.max(1, Math.min(180, cur + delta))
    var key = root.timerPreset === "focus" ? "timerFocusMin" : (root.timerPreset === "short" ? "timerShortMin" : "timerLongMin")
    root.setLayoutPref(key, next)
    if (!root.timerRunning) {
      root.timerTotal = next * 60
      root.timerRemaining = next * 60
    }
  }

  function timerToggle() {
    if (root.timerRunning) {
      root.timerRunning = false
      root.timerRemaining = Math.max(0, Math.ceil((root.timerEndAt - Date.now()) / 1000))
      root.timerEndAt = 0
    } else {
      if (root.timerRemaining <= 0) root.timerRemaining = root.timerTotal
      root.timerEndAt = Date.now() + root.timerRemaining * 1000
      root.timerRunning = true
    }
  }

  function timerReset() {
    root.timerRunning = false
    root.timerEndAt = 0
    root.timerRemaining = root.timerTotal
  }

  function timerTick() {
    if (!root.timerRunning) return
    var rem = Math.max(0, Math.ceil((root.timerEndAt - Date.now()) / 1000))
    root.timerRemaining = rem
    if (rem <= 0) {
      root.timerRunning = false
      root.timerEndAt = 0
      var label = root.timerPresetLabel(root.timerPreset)
      var mins = Math.round(root.timerTotal / 60)
      var hist = root.timerHistory.slice()
      hist.unshift({ label: label, minutes: mins, endedAt: Date.now() })
      root.timerHistory = hist.slice(0, 5)
      root.timerRemaining = root.timerTotal
      Quickshell.execDetached([
        "omarchy-notification-send",
        root.tr("timer.notifTitle"),
        root.tr("timer.notifBody", label, mins)
      ])
    }
  }

  readonly property string timerClock: {
    var s = Math.max(0, Math.round(root.timerRemaining))
    var m = Math.floor(s / 60)
    var sec = s % 60
    return (m < 10 ? "0" : "") + m + ":" + (sec < 10 ? "0" : "") + sec
  }

  // --- Obsidian quick note ---
  readonly property string obsidianScript: pluginDir + "/scripts/obsidian_ctl.py"
  readonly property string obsidianInboxPath: root.layoutConfig && root.layoutConfig.obsidianInbox ? String(root.layoutConfig.obsidianInbox) : "~/gdrive/notes/inbox.md"
  property bool obsidianBusy: false
  property string obsidianLastResult: ""
  property bool obsidianLastOk: false

  function addObsidianNote(text) {
    var t = String(text || "").trim()
    if (!t || obsidianProc.running) return
    root.obsidianBusy = true
    root.obsidianLastResult = ""
    obsidianProc.command = ["/usr/bin/python3", root.obsidianScript, "append", root.obsidianInboxPath, t]
    obsidianProc.running = true
  }

  // --- Calendar (gog) ---
  readonly property string calendarScript: pluginDir + "/scripts/calendar_ctl.py"
  property var calendarState: ({ ok: false, events: [], error: "" })
  property bool calendarBusy: false
  property double calendarUpdatedAt: 0

  function refreshCalendar(force) {
    if (calendarProc.running) return
    if (!force && root.calendarUpdatedAt > 0 && Date.now() - root.calendarUpdatedAt < 5 * 60 * 1000) return
    root.calendarBusy = true
    calendarProc.command = ["/usr/bin/python3", root.calendarScript]
    calendarProc.running = true
  }

  function formatClock(ms) {
    var loc = Qt.locale(Commons.I18n.formatLocale)
    return loc.toString(new Date(Number(ms)), "HH:mm")
  }

  function formatDay(ms) {
    var loc = Qt.locale(Commons.I18n.formatLocale)
    return loc.toString(new Date(Number(ms)), "ddd d MMM")
  }

  function openCalendarApp() {
    root.close()
    Quickshell.execDetached(["omarchy-launch-or-focus-webapp", "calendar", "https://calendar.google.com"])
  }

  // --- Todoist ---
  readonly property string todoistScript: pluginDir + "/scripts/todoist_ctl.py"
  property var todoistState: ({ ok: false, tasks: [], error: "" })
  property bool todoistBusy: false
  property bool todoistMutating: false
  property bool todoistRefreshPending: false
  property var todoistPendingClose: ({})
  property string todoistActionTaskId: ""

  function todoistClearPendingClose(id) {
    var next = Object.assign({}, root.todoistPendingClose)
    if (next[String(id)]) {
      delete next[String(id)]
      root.todoistPendingClose = next
    }
  }

  function refreshTodoist() {
    if (todoistProc.running) {
      root.todoistRefreshPending = true
      return
    }
    root.todoistRefreshPending = false
    root.todoistBusy = true
    todoistProc.command = ["/usr/bin/python3", root.todoistScript, "list"]
    todoistProc.running = true
  }

  function openTodoistApp() {
    root.close()
    Quickshell.execDetached(["omarchy-launch-or-focus-webapp", "todoist", "https://app.todoist.com"])
  }

  function todoistAdd(text) {
    var t = String(text || "").trim()
    if (!t || todoistActionProc.running) return
    root.todoistActionTaskId = ""
    root.todoistMutating = true
    todoistActionProc.command = ["/usr/bin/python3", root.todoistScript, "add", t]
    todoistActionProc.running = true
  }

  function todoistClose(taskId) {
    var id = String(taskId || "").trim()
    if (!id || todoistActionProc.running) return
    // Hide immediately, and keep it hidden across any in-flight list refresh
    // until the server stops returning it. Restored if close fails.
    var pending = Object.assign({}, root.todoistPendingClose)
    pending[id] = true
    root.todoistPendingClose = pending
    var cur = root.todoistState || ({ ok: false, tasks: [], error: "" })
    var tasks = Array.isArray(cur.tasks) ? cur.tasks : []
    root.todoistState = {
      ok: cur.ok !== false,
      error: String(cur.error || ""),
      tasks: tasks.filter(function(t) { return String(t && t.id) !== id })
    }
    root.todoistActionTaskId = id
    root.todoistMutating = true
    todoistActionProc.command = ["/usr/bin/python3", root.todoistScript, "close", id]
    todoistActionProc.running = true
  }

  // --- Updates ---
  readonly property string updatesScript: pluginDir + "/scripts/updates_ctl.py"
  property var updatesState: ({ ok: false, repo: [], aur: [], total: 0 })
  property bool updatesBusy: false
  property double updatesUpdatedAt: 0
  readonly property int updatesTotal: root.updatesState && root.updatesState.total !== undefined ? Number(root.updatesState.total) : 0

  function refreshUpdates(force) {
    if (updatesProc.running) return
    if (!force && root.updatesUpdatedAt > 0 && Date.now() - root.updatesUpdatedAt < 30 * 60 * 1000) return
    root.updatesBusy = true
    updatesProc.command = ["/usr/bin/python3", root.updatesScript]
    updatesProc.running = true
  }

  function startSystemUpdate() {
    root.close()
    Quickshell.execDetached(["omarchy-launch-tui", "omarchy-update"])
  }

  // --- Docker ---
  readonly property string dockerScript: pluginDir + "/scripts/docker_ctl.py"
  property var dockerState: ({ ok: false, error: "", containers: [] })
  property bool dockerBusy: false

  function refreshDocker() {
    if (dockerProc.running) return
    root.dockerBusy = true
    dockerProc.command = ["/usr/bin/python3", root.dockerScript, "list"]
    dockerProc.running = true
  }

  function dockerAction(kind, name) {
    if (dockerActionProc.running) return
    dockerActionProc.command = ["/usr/bin/python3", root.dockerScript, String(kind), String(name)]
    dockerActionProc.running = true
  }

  // --- Home Assistant ---
  readonly property string haScript: pluginDir + "/scripts/homeassistant_ctl.py"
  readonly property string haEntitiesPref: root.layoutConfig && root.layoutConfig.haEntities ? String(root.layoutConfig.haEntities) : ""
  property var haState: ({ ok: false, error: "", entities: [] })
  property bool haBusy: false

  function refreshHomeAssistant() {
    if (haProc.running) return
    root.haBusy = true
    haProc.command = ["/usr/bin/python3", root.haScript, "list", root.haEntitiesPref]
    haProc.running = true
  }

  function toggleHomeAssistant(entityId) {
    if (!entityId || haActionProc.running) return
    haActionProc.command = ["/usr/bin/python3", root.haScript, "toggle", String(entityId)]
    haActionProc.running = true
  }

  // --- Tailscale ---
  readonly property string tailscaleScript: pluginDir + "/scripts/tailscale_ctl.py"
  property var tailscaleState: ({ ok: false, error: "", state: "", running: false, hostname: "", ips: [], peers: [] })
  property bool tailscaleBusy: false
  property bool taildropBusy: false

  function refreshTailscale() {
    if (tailscaleProc.running) return
    root.tailscaleBusy = true
    tailscaleProc.command = ["/usr/bin/python3", root.tailscaleScript, "status"]
    tailscaleProc.running = true
  }

  function setTailscaleRunning(up) {
    if (tailscaleActionProc.running) return
    tailscaleActionProc.command = ["/usr/bin/python3", root.tailscaleScript, up ? "up" : "down"]
    tailscaleActionProc.running = true
  }

  function taildropSend(peer) {
    if (!peer || taildropProc.running) return
    root.close()
    root.taildropBusy = true
    taildropProc.command = ["/usr/bin/python3", root.tailscaleScript, "send", String(peer)]
    taildropProc.running = true
  }

  // --- Clipboard history ---
  readonly property string clipboardScript: pluginDir + "/scripts/clipboard_ctl.py"
  property var clipboardHistory: []

  function copyClipboardIndex(i) {
    var idx = Math.round(Number(i))
    if (idx < 0 || idx >= root.clipboardHistory.length) return
    Quickshell.execDetached(["/usr/bin/python3", root.clipboardScript, "copy", String(idx)])
  }

  function clearClipboardHistory() {
    root.clipboardHistory = []
    Quickshell.execDetached(["/usr/bin/python3", root.clipboardScript, "clear"])
  }

  // --- Devices / headsets / wave3 ---
  readonly property string headsetScript: pluginDir + "/scripts/headset_ctl.py"
  readonly property string wave3SyncScript: pluginDir + "/scripts/wave3_mute_sync.py"
  property var headsetState: ({})
  property bool headsetBusy: false
  property double headsetUpdatedAt: 0
  property string headsetActionMessage: ""
  property bool headsetActionError: false
  property var pendingHeadsetCommand: null
  property bool lastHeadsetActionOk: true
  property int batteryTick: 0
  property var wave3SyncState: ({ available: false, card: -1, numid: -1, sources: [], primary: "", muted: false })

  readonly property var upowerDevicesList: (UPower.devices && UPower.devices.values) ? UPower.devices.values : []

  function targetKeyForName(name) {
    var n = String(name || "").toLowerCase()
    if (n.indexOf("wh-1000xm") >= 0 || n.indexOf("wf-1000xm") >= 0 || n.indexOf("wh-") >= 0 || n.indexOf("wf-") >= 0 || n.indexOf("sony") >= 0) return "sony"
    if (n.indexOf("airpods") >= 0) return "airpods"
    if (n.indexOf("cmf") >= 0 || n.indexOf("nothing") >= 0) return "cmf"
    return ""
  }

  function headsetDefaults(target) {
    if (target === "sony") {
      return {
        label: "Sony WH-1000XM5", tool: null, available: false, paired: false, connected: false,
        address: "", name: "Sony WH-1000XM5", battery: -1, batteryParts: [], noiseMode: "",
        noiseModes: ["anc", "ambient", "off"], ambientLevel: null, speakToChat: null, dsee: null,
        eqPreset: "", eqPresets: ["off", "bright", "excited", "mellow", "relaxed", "vocal", "bass", "speech", "custom", "user_1", "user_2"], eqBands: [], clearBass: null, capabilities: {}, error: ""
      }
    }
    if (target === "airpods") {
      return {
        label: "AirPods Pro 3", tool: null, available: false, paired: false, connected: false,
        address: "", name: "AirPods Pro 3", battery: -1, batteryParts: [], noiseMode: "",
        noiseModes: ["anc", "adaptive", "transparency", "off"], ambientLevel: null, speakToChat: null, dsee: null,
        eqPreset: "", eqPresets: [], eqBands: [], clearBass: null, capabilities: {}, error: ""
      }
    }
    return {
      label: "CMF Buds 2 Pro", tool: null, available: false, paired: false, connected: false,
      address: "", name: "CMF Buds 2 Pro", battery: -1, batteryParts: [], noiseMode: "",
      noiseModes: ["high", "mid", "low", "adaptive", "transparency", "off"], ambientLevel: null, speakToChat: null, dsee: null,
      eqPreset: "", eqPresets: ["dirac", "pop", "rock", "classical", "electronic", "vocals", "custom"], eqBands: [], clearBass: null, capabilities: {}, error: ""
    }
  }

  function headsetInfo(target) {
    var def = headsetDefaults(target)
    var cur = root.headsetState ? root.headsetState[target] : null
    if (!cur) return def
    return Object.assign({}, def, cur)
  }

  function noiseModeLabel(mode) {
    var m = String(mode || "").toLowerCase()
    if (m === "anc") return root.tr("noise.anc")
    if (m === "ambient") return root.tr("noise.ambient")
    if (m === "off") return root.tr("noise.off")
    if (m === "transparency") return root.tr("noise.transparency")
    if (m === "adaptive") return root.tr("noise.adaptive")
    if (m === "high") return root.tr("noise.high")
    if (m === "mid") return root.tr("noise.mid")
    if (m === "low") return root.tr("noise.low")
    return m
  }

  function eqPresetLabel(preset) {
    var p = String(preset || "")
    if (!p) return ""
    if (p === "custom") return "Manual"
    if (p === "user_1") return "Custom 1"
    if (p === "user_2") return "Custom 2"
    return p.charAt(0).toUpperCase() + p.slice(1).replace(/_/g, " ")
  }

  readonly property var deviceBatteryRows: {
    var tick = root.batteryTick
    var rows = []
    var seen = ({})
    var targets = [
      { key: "sony", name: "Sony WH-1000XM5", match: ["wh-1000xm", "wf-1000xm", "wh-", "wf-", "sony"], glyph: String.fromCodePoint(0xF02CB) },
      { key: "airpods", name: "AirPods Pro 3", match: ["airpods"], glyph: String.fromCodePoint(0xF02CB) },
      { key: "cmf", name: "CMF Buds 2 Pro", match: ["cmf", "nothing"], glyph: String.fromCodePoint(0xF02CB) }
    ]
    if (root.batteryPresent) {
      seen["laptop"] = true
      rows.push({
        key: "laptop", name: root.tr("devices.laptop"), glyph: root.batteryGlyph(root.batteryPercent, root.batteryCharging),
        percent: root.batteryPercent, connected: true, kind: "laptop", target: "",
        status: root.batteryCharging ? root.tr("battery.charging") : root.tr("devices.onBattery")
      })
    }
    var upList = root.upowerDevicesList || []
    var bt = []
    if (root.btGroups) {
      var conn = root.btGroups.connected || []
      for (var ci = 0; ci < conn.length; ci++) bt.push(conn[ci])
    }
    for (var i = 0; i < bt.length; i++) {
      var r = bt[i]
      if (!r || !r.address || seen[r.address]) continue
      seen[r.address] = true
      var pct = (r.batteryAvailable && r.batteryPercent >= 0) ? r.batteryPercent : -1
      for (var u = 0; u < upList.length; u++) {
        var dev = upList[u]
        if (!dev || pct >= 0) continue
        var np = String(dev.nativePath || "").replace(/_/g, ":").toUpperCase()
        var dm = String(dev.model || "").toLowerCase()
        var pv = Number(dev.percentage)
        if (dev.percentage !== undefined && pv >= 0 && (np.indexOf(String(r.address).toUpperCase()) >= 0 || (dm !== "" && dm === String(r.name).toLowerCase()))) {
          pct = Math.round(pv <= 1 && pv > 0 ? pv * 100 : pv)
        }
      }
      var tf = root.targetKeyForName(r.name)
      if (tf !== "" && root.headsetState && root.headsetState[tf]) {
        var hs = root.headsetState[tf]
        if (hs.connected && Number(hs.battery) >= 0) pct = Number(hs.battery)
      }
      var glyph = r.glyph || String.fromCodePoint(0xF02CB)
      for (var ti = 0; ti < targets.length; ti++) {
        if (targets[ti].key === tf) { glyph = targets[ti].glyph; break }
      }
      rows.push({
        key: r.address, name: r.name, glyph: glyph, percent: pct, connected: true,
        kind: "bluetooth", target: tf, status: root.tr("common.connected")
      })
    }
    for (var k = 0; k < upList.length; k++) {
      var d = upList[k]
      if (!d || d.isLaptopBattery || d === UPower.displayDevice || !d.isPresent) continue
      var nativePath = String(d.nativePath || "")
      if (nativePath.indexOf("/org/bluez/") >= 0) continue
      var model = String(d.model || "").trim()
      if (!model) continue
      var upct = Number(d.percentage)
      if (d.percentage === undefined || upct < 0) continue
      var dup = false
      for (var j = 0; j < rows.length; j++) {
        if (String(rows[j].name).toLowerCase() === model.toLowerCase()) { dup = true; break }
      }
      if (dup) continue
      var pct2 = Math.round(upct <= 1 && upct > 0 ? upct * 100 : upct)
      rows.push({
        key: "up:" + String(d.nativePath || model), name: model, glyph: root.batteryGlyph(pct2, false), percent: pct2,
        connected: true, kind: "upower", target: root.targetKeyForName(model),
        status: root.tr("common.connected")
      })
    }
    for (var t = 0; t < targets.length; t++) {
      var tg = targets[t]
      var found = false
      for (var ri = 0; ri < rows.length; ri++) {
        if (rows[ri].target === tg.key) { found = true; break }
      }
      if (found) continue
      var hs = root.headsetState ? root.headsetState[tg.key] : null
      if (!hs || !hs.connected) continue
      var hb = (hs.battery !== undefined && Number(hs.battery) >= 0) ? Math.round(Number(hs.battery)) : -1
      rows.push({
        key: "target:" + tg.key, name: hs.name && hs.name !== "" ? hs.name : tg.name, glyph: tg.glyph,
        percent: hb, connected: true, kind: "target", target: tg.key, status: root.tr("common.connected")
      })
    }
    return rows
  }

  readonly property int connectedDeviceCount: deviceBatteryRows.length + (wave3SyncState.available ? 1 : 0)

  function refreshWave3State() {
    if (!wave3SyncProc.running) wave3SyncProc.running = true
  }

  function refreshHeadsetState(force) {
    if (headsetProc.running || headsetActionProc.running || root.pendingHeadsetCommand) return
    if (!force && root.headsetUpdatedAt > 0 && Date.now() - root.headsetUpdatedAt < 60000) return
    root.headsetBusy = true
    headsetProc.command = ["/usr/bin/python3", root.headsetScript, "probe"]
    headsetProc.running = true
  }

  function applyHeadsetLocal(target, key, value) {
    var cur = root.headsetState ? Object.assign({}, root.headsetState) : {}
    var info = cur[target] ? Object.assign({}, cur[target]) : {}
    var v = String(value || "").toLowerCase()
    if (key === "noise") info.noiseMode = v
    else if (key === "eq") info.eqPreset = v
    else if (key === "ambient-level") {
      var n = Number(value)
      if (!isNaN(n)) info.ambientLevel = n
    } else if (key === "speak-to-chat") info.speakToChat = v === "on"
    else if (key === "dsee") info.dsee = v === "on"
    else return
    cur[target] = info
    root.headsetState = cur
  }

  function startHeadsetAction(cmd) {
    root.lastHeadsetActionOk = true
    root.pendingHeadsetCommand = null
    headsetActionProc.command = ["/usr/bin/python3", root.headsetScript, "set", cmd.target, cmd.key, cmd.value]
    headsetActionProc.running = true
  }

  function setHeadsetCommand(target, key, value) {
    if (!target) return
    var cmd = { target: String(target), key: String(key), value: String(value) }
    root.applyHeadsetLocal(cmd.target, cmd.key, cmd.value)
    if (headsetActionProc.running) {
      root.pendingHeadsetCommand = cmd
      return
    }
    root.startHeadsetAction(cmd)
  }

  readonly property var visibleQuickActions: {
    var all = [
      { key: "screenshot", icon: "󰄀", label: root.tr("action.screenshot"), cmd: ["bash", "-lc", "sleep 0.18 && omarchy-capture-screenshot"] },
      { key: "record", icon: "󰕧", label: root.tr("action.record"), cmd: ["bash", "-lc", "sleep 0.18 && omarchy-screenrecord"] },
      { key: "style", icon: "󰸌", label: root.tr("action.style"), cmd: ["omarchy-menu", "toggle", "style"] },
      { key: "lock", icon: "󰌾", label: root.tr("action.lock"), cmd: ["omarchy-system-lock"] },
      { key: "bitwarden", icon: String.fromCodePoint(0xF0498), label: "Bitwarden", cmd: ["bash", "-lc", "sleep 0.18 && bitwarden-desktop"] }
    ]
    var out = []
    for (var i = 0; i < all.length; i++) {
      if (tileVisible(all[i].key)) out.push(all[i])
    }
    return out
  }

  // =========================================================================
  // LOCALSEND STATE
  // =========================================================================
  readonly property string lsCliScript: pluginDir + "/scripts/localsend_drop.py"
  property bool lsRunning: false
  property bool lsAutostart: false
  property bool lsWantRunning: false
  property bool lsUserStopped: false
  property string lsAlias: ""
  property string lsIp: ""
  property int lsPort: 53317
  property string lsSaveDir: ""
  property string lsShortFp: ""
  property bool lsAutoAcceptAll: false
  property string lsError: ""
  property var lsPeers: []
  property var lsRemembered: []
  property var lsRecent: []
  property var lsActiveTransfers: []
  property var lsHiddenTransferIds: ({})
  property int lsNotifOffsetPx: 0
  property int lsLiveToastCount: 0
  property int lsProbeToastCount: 0
  property bool lsEditingAlias: false
  property string lsAliasDraft: ""

  ListModel { id: lsTransfersModel }

  readonly property var lsVisibleToasts: {
    if (opened && currentPage === "localsend") return []
    var out = []
    for (var i = 0; i < lsActiveTransfers.length; i++) {
      var t = lsActiveTransfers[i]
      if (!t || !t.id) continue
      if (lsHiddenTransferIds[String(t.id)]) continue
      out.push(t)
    }
    return out
  }
  readonly property var lsPrimaryToast: lsVisibleToasts.length > 0 ? lsVisibleToasts[0] : null

  readonly property string lsSubtitle: {
    if (!lsRunning) return tr("common.off")
    if (lsActiveTransfers.length > 0) {
      var t0 = lsActiveTransfers[0]
      var verb = t0.direction === "send" ? "Sending" : "Receiving"
      return t0.status === "waiting" ? (verb + "…") : (verb + " " + Math.round(Number(t0.percent || 0)) + "%")
    }
    if (lsPeers.length > 0) return lsPeers.length + " nearby"
    return lsAlias || tr("common.on")
  }

  function hideLsToast(tid) {
    if (!tid) return
    var copy = Object.assign({}, root.lsHiddenTransferIds)
    copy[String(tid)] = true
    root.lsHiddenTransferIds = copy
  }

  function updateNotifOffsetFromLiveJson(raw) {
    try {
      var arr = JSON.parse(String(raw || "[]"))
      if (!Array.isArray(arr) || arr.length === 0) {
        root.lsLiveToastCount = 0
        root.lsNotifOffsetPx = root.lsProbeToastCount > 0 ? Math.min(480, root.lsProbeToastCount * Style.space(116)) : 0
        return
      }
      var decks = {}
      var deckCount = 0
      var totalH = 0
      for (var i = 0; i < arr.length; i++) {
        var r = arr[i]
        if (!r) continue
        var gk = String(r.groupKey || r.key || i)
        if (decks[gk]) continue
        decks[gk] = true
        deckCount++
        var hasDeeds = !!(r.execActions || r.code || r.link)
        totalH += Style.space(hasDeeds ? 124 : 92) + Style.space(11)
      }
      root.lsLiveToastCount = deckCount
      root.lsNotifOffsetPx = Math.min(480, totalH)
    } catch (e) {}
  }

  function applyLocalSendJson(raw) {
    try {
      var data = JSON.parse(String(raw || "{}"))
      if (!data || typeof data !== "object") return
      root.lsRunning = !!data.running
      if (data.autostart !== undefined) {
        root.lsAutostart = !!data.autostart
        if (root.lsAutostart && !root.lsRunning && !root.lsUserStopped && !root.lsWantRunning) {
          root.lsWantRunning = true
          lsStartSettleTimer.restart()
        }
      }
      root.lsAlias = String(data.alias || "")
      root.lsIp = String(data.ip || "")
      root.lsPort = Number(data.port || 53317)
      root.lsSaveDir = String(data.saveDir || "")
      root.lsShortFp = String(data.shortFingerprint || "")
      root.lsAutoAcceptAll = !!data.autoAcceptAll
      root.lsError = String(data.error || "")
      root.lsPeers = Array.isArray(data.peers) ? data.peers : []
      root.lsRemembered = Array.isArray(data.remembered) ? data.remembered : []
      root.lsRecent = Array.isArray(data.recent) ? data.recent : []
      var nextTx = Array.isArray(data.activeTransfers) ? data.activeTransfers : []
      root.lsActiveTransfers = nextTx
      for (var ti = lsTransfersModel.count - 1; ti >= 0; ti--) {
        var existingId = String(lsTransfersModel.get(ti).tid || "")
        var stillHere = false
        for (var tj = 0; tj < nextTx.length; tj++) {
          if (String(nextTx[tj].id || "") === existingId) { stillHere = true; break }
        }
        if (!stillHere) lsTransfersModel.remove(ti)
      }
      for (var tk = 0; tk < nextTx.length; tk++) {
        var tx = nextTx[tk]
        var tid = String(tx.id || "")
        var rowData = {
          tid: tid,
          direction: String(tx.direction || "receive"),
          peerAlias: String(tx.peerAlias || "Device"),
          fileName: String(tx.fileName || ""),
          filesDone: Number(tx.filesDone || 0),
          filesTotal: Number(tx.filesTotal || 1),
          bytesTransferred: Number(tx.bytesTransferred || 0),
          totalBytes: Number(tx.totalBytes || 0),
          percent: Number(tx.percent || 0),
          status: String(tx.status || "transferring")
        }
        var foundIdx = -1
        for (var tm = 0; tm < lsTransfersModel.count; tm++) {
          if (String(lsTransfersModel.get(tm).tid || "") === tid) { foundIdx = tm; break }
        }
        if (foundIdx >= 0) lsTransfersModel.set(foundIdx, rowData)
        else lsTransfersModel.append(rowData)
      }
      if (nextTx.length === 0 && Object.keys(root.lsHiddenTransferIds).length > 0) {
        root.lsHiddenTransferIds = ({})
      }
    } catch (e) {}
  }

  function refreshLocalSend() {
    if (lsStatusProc.running) return
    lsStatusProc.command = ["/usr/bin/python3", root.lsCliScript, "status"]
    lsStatusProc.running = true
  }

  function runLocalSendCli(args) {
    if (lsActionProc.running) return
    lsActionProc.command = ["/usr/bin/python3", root.lsCliScript].concat(args)
    lsActionProc.running = true
  }

  function toggleLocalSend() {
    if (root.lsRunning || lsDaemonProc.running || root.lsWantRunning) {
      root.lsUserStopped = true
      root.lsWantRunning = false
      root.lsRunning = false
      runLocalSendCli(["off"])
    } else {
      root.lsUserStopped = false
      root.lsWantRunning = true
      lsStartSettleTimer.restart()
    }
  }
  function scanLocalSend() { runLocalSendCli(["scan"]) }
  function toggleLsAutostart() { runLocalSendCli(["autostart", "toggle"]) }
  function toggleLsAutoAcceptAll() { runLocalSendCli(["set-auto-accept", "toggle"]) }

  function saveLsAlias(text) {
    var trimmed = String(text || "").trim()
    root.lsEditingAlias = false
    if (!trimmed || trimmed === root.lsAlias) return
    runLocalSendCli(["set-alias", trimmed])
  }

  function rememberLsPeer(peer) {
    if (!peer || !peer.fingerprint) return
    runLocalSendCli([
      "remember",
      String(peer.fingerprint),
      String(peer.alias || ""),
      String(peer.deviceModel || ""),
      String(peer.deviceType || "mobile")
    ])
  }

  function forgetLsDevice(fp) { if (fp) runLocalSendCli(["forget", String(fp)]) }

  function sendLsToPeer(peer) {
    if (!peer) return
    var target = String(peer.fingerprint || peer.ip || "")
    if (!target) return
    root.close()
    Quickshell.execDetached(["/usr/bin/python3", root.lsCliScript, "pick-and-send", target])
  }

  function pickLsSaveDir() {
    root.close()
    Quickshell.execDetached(["/usr/bin/python3", root.lsCliScript, "pick-dir"])
  }

  function openLsSaveDir() {
    root.close()
    Quickshell.execDetached(["/usr/bin/python3", root.lsCliScript, "open-dir"])
  }

  function openLsRecentItem(item) {
    if (!item) return
    if (item.path && String(item.path) !== "") {
      root.close()
      Quickshell.execDetached(["/usr/bin/python3", root.lsCliScript, "open", String(item.path)])
    } else if (item.text) {
      root.copyTextToClipboard(String(item.text))
    }
  }

  function lsDeviceGlyph(dtype) {
    var t = String(dtype || "").toLowerCase()
    if (t === "mobile") return "󰄜"
    if (t === "web") return "󰖟"
    if (t === "server" || t === "headless") return "󰒋"
    return "󰌢"
  }

  function lsFormatBytes(n) {
    var v = Number(n || 0)
    if (!isFinite(v) || v <= 0) return "0 B"
    var units = ["B", "KB", "MB", "GB"]
    var i = 0
    while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
    return (i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i]
  }

  function lsShortPath(p) {
    var s = String(p || "")
    if (homeDir && s.indexOf(homeDir) === 0) return "~" + s.slice(homeDir.length)
    return s
  }

  // =========================================================================
  // AUDIO (PIPEWIRE + OMARCHY AVAILABILITY FILTER)
  // =========================================================================
  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  readonly property var pwNodes: Pipewire.nodes ? Pipewire.nodes.values : []
  property string volumeSinkName: ""
  property real wheelAccumulator: 0
  property var sinkAvailability: ({ map: ({}), loaded: false })
  property var sourceAvailability: ({ map: ({}), loaded: false })

  readonly property var allNodeNames: {
    var names = []
    for (var i = 0; i < pwNodes.length; i++) {
      if (pwNodes[i] && pwNodes[i].name) names.push(String(pwNodes[i].name))
    }
    return names
  }

  function platformHidesAudio(node) {
    return !!node && AudioNodes.platformHides(node.name, allNodeNames)
  }

  readonly property var rawSinks: {
    var list = []
    for (var i = 0; i < pwNodes.length; i++) {
      var n = pwNodes[i]
      if (n && n.isSink && !n.isStream && !platformHidesAudio(n)) list.push(n)
    }
    return list
  }

  readonly property var rawSources: {
    var list = []
    for (var i = 0; i < pwNodes.length; i++) {
      var n = pwNodes[i]
      if (!n || n.isSink || n.isStream || platformHidesAudio(n)) continue
      if (String(n.name || "") === "quickshell" || Model.isMonitorSource(n)) continue
      list.push(n)
    }
    return list
  }

  readonly property string audioHwScript: pluginDir + "/scripts/audio_hw.py"
  readonly property string micMeterScript: pluginDir + "/scripts/mic_meter.py"
  property var audioHw: ({ present: false, cardIndex: -1, cardId: "", name: "", controls: [] })

  readonly property var filteredSinks: Model.sortAudioNodes(
    Model.filterAvailableSinks(rawSinks, sinkAvailability, sink),
    false,
    audioHw
  )
  readonly property var filteredSources: Model.sortAudioNodes(
    Model.filterAvailableSources(rawSources, sourceAvailability, source),
    true,
    audioHw
  )

  readonly property var candidateStreams: {
    var list = []
    for (var i = 0; i < pwNodes.length; i++) {
      var n = pwNodes[i]
      if (n && n.isStream && Model.isPlaybackStream(n) && n.audio && !platformHidesAudio(n)) {
        if (String(n.name || "").indexOf("omarchy_speaker_tuning") === 0) continue
        list.push(n)
      }
    }
    return list
  }

  PwObjectTracker { objects: root.rawSinks }
  PwObjectTracker { objects: root.rawSources }
  PwObjectTracker { objects: root.candidateStreams }

  readonly property var volumeSink: {
    if (volumeSinkName === "" || !sink) return sink
    if (volumeSinkName === String(sink.name)) return sink
    for (var i = 0; i < pwNodes.length; i++) {
      var n = pwNodes[i]
      if (n && n.isSink && !n.isStream && String(n.name) === volumeSinkName && n.audio) return n
    }
    return sink
  }

  readonly property real outputVolume: volumeSink && volumeSink.audio ? volumeSink.audio.volume : 0
  readonly property bool outputMuted: volumeSink && volumeSink.audio ? volumeSink.audio.muted : false
  readonly property real inputVolume: source && source.audio ? source.audio.volume : 0
  readonly property bool inputMuted: source && source.audio ? source.audio.muted : false
  readonly property string activeSinkLabel: Model.friendlyDeviceLabel(volumeSink || sink, tr("sound.device"))

  onSinkChanged: resolveVolumeSink()

  function resolveVolumeSink() {
    if (!volumeSinkProc.running) volumeSinkProc.running = true
  }

  function refreshAudioAvailability() {
    if (!sinkAvailProc.running) sinkAvailProc.running = true
    if (!sourceAvailProc.running) sourceAvailProc.running = true
    refreshAudioHw()
  }

  function refreshAudioHw() {
    if (audioHwProc.running) return
    audioHwProc.command = ["/usr/bin/python3", root.audioHwScript]
    audioHwProc.running = true
  }

  function toggleAudioHwControl(ctrl) {
    if (!ctrl || !root.audioHw || root.audioHw.cardIndex < 0) return
    if (audioHwProc.running) return
    var nextVal = ""
    if (ctrl.kind === "bool") {
      nextVal = ctrl.value ? "off" : "on"
    } else if (ctrl.kind === "enum" && Array.isArray(ctrl.items) && ctrl.items.length > 0) {
      var curIdx = ctrl.items.indexOf(String(ctrl.value))
      var nextIdx = (curIdx + 1) % ctrl.items.length
      nextVal = String(nextIdx)
    } else {
      return
    }
    audioHwProc.command = [
      "/usr/bin/python3",
      root.audioHwScript,
      "set",
      String(root.audioHw.cardIndex),
      String(ctrl.numid),
      nextVal
    ]
    audioHwProc.running = true
  }

  function outputIcon(vol) {
    if (!sink || !sink.audio) return "󰖁"
    if (Model.isHeadphones(sink)) return "󰋋"
    if (outputMuted) return "󰖁"
    var v = vol === undefined ? outputVolume : vol
    if (v >= 0.67) return "󰕾"
    if (v >= 0.34) return "󰖀"
    if (v > 0) return "󰕿"
    return "󰖁"
  }

  function setOutputVolume(v) {
    if (!volumeSink || !volumeSink.audio) return outputVolume
    var clamped = Math.max(0, Math.min(1, v))
    volumeSink.audio.volume = clamped
    return clamped
  }

  function toggleOutputMute() {
    if (volumeSink && volumeSink.audio) volumeSink.audio.muted = !volumeSink.audio.muted
  }

  function setInputVolume(v) {
    if (!source || !source.audio) return
    source.audio.volume = Math.max(0, Math.min(1, v))
  }

  function toggleInputMute() {
    if (source && source.audio) source.audio.muted = !source.audio.muted
  }

  function setDefaultSink(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSink = node
    if (node.id !== undefined && node.name) {
      Quickshell.execDetached(["omarchy-audio-output-set-default", String(node.id), String(node.name)])
    }
  }

  function setDefaultSource(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSource = node
    if (node.id !== undefined && node.name) {
      Quickshell.execDetached(["omarchy-audio-input-set-default", String(node.id), String(node.name)])
    }
  }

  function showVolumeOsd(vol) {
    Quickshell.execDetached([
      "omarchy-shell", "shell", "summon", "omarchy.osd",
      JSON.stringify({ icon: outputIcon(vol), value: Math.round(vol * 100) })
    ])
  }

  // =========================================================================
  // DISPLAY / MONITORS (OFFICIAL OMARCHY COMMANDS)
  // =========================================================================
  property bool brightnessAvailable: true
  property int brightnessPercent: 100
  property int pendingBrightnessPercent: 100
  property string pendingBrightnessMonitor: ""
  property bool brightnessSetQueued: false
  property string focusedMonitor: ""
  property string selectedMonitorName: ""
  property string monitorScale: "1.6"
  property var displays: []
  readonly property var scalePresets: ["1", "1.25", "1.6", "2", "3"]
  readonly property var textSizeStops: [9, 10, 11, 12, 14, 16, 20]

  readonly property var monitorSegments: Model.buildMonitorSegments(displays, scalePresets, tr("display.builtIn"))
  readonly property var selectedMonitorSegment: {
    var segs = monitorSegments
    if (!segs || segs.length === 0) return null
    var focused = null
    for (var i = 0; i < segs.length; i++) {
      if (selectedMonitorName !== "" && segs[i].name === selectedMonitorName) return segs[i]
      if (segs[i].focused && !focused) focused = segs[i]
    }
    return focused || segs[0]
  }
  readonly property int activeMonitorBrightness: {
    var m = selectedMonitorSegment
    if (m && m.brightnessAvailable) return m.brightness
    return brightnessPercent
  }
  readonly property string displayCardSummary: {
    var m = selectedMonitorSegment
    if (m) return m.shortRes + " · " + m.refreshWhole + " Hz · " + m.scale + "×"
    return (brightnessAvailable ? brightnessPercent + "% · " : "") + monitorScale + "×"
  }

  function setBrightness(val, monitorName) {
    var pct = Model.clampBrightness(val)
    var target = String(monitorName || (selectedMonitorSegment ? selectedMonitorSegment.name : focusedMonitor) || "")
    brightnessPercent = pct
    pendingBrightnessPercent = pct
    pendingBrightnessMonitor = target
    if (setBrightnessProc.running) {
      brightnessSetQueued = true
      return
    }
    brightnessSetQueued = false
    var cmd = ["omarchy-brightness-display", "--no-osd"]
    if (target) {
      cmd.push("--monitor")
      cmd.push(target)
    }
    cmd.push(pct + "%")
    setBrightnessProc.command = cmd
    setBrightnessProc.running = true
  }

  function runMonitorAction(cmd) {
    if (monitorActionProc.running) return
    monitorActionProc.command = cmd
    monitorActionProc.running = true
  }

  function setMonitorResolution(monitorName, modeSpec) {
    if (!modeSpec) return
    var cmd = ["omarchy-hyprland-monitor-resolution"]
    if (monitorName) {
      cmd.push("--monitor")
      cmd.push(String(monitorName))
    }
    cmd.push(String(modeSpec))
    runMonitorAction(cmd)
  }

  function setDisplayScale(scale, monitorName) {
    monitorScale = String(scale)
    var cmd = ["omarchy-hyprland-monitor-scaling"]
    if (monitorName) {
      cmd.push("--monitor")
      cmd.push(String(monitorName))
    }
    cmd.push(String(scale))
    runMonitorAction(cmd)
  }

  function setMonitorRotation(monitorName, degrees) {
    var cmd = ["omarchy-hyprland-monitor-rotate"]
    if (monitorName) {
      cmd.push("--monitor")
      cmd.push(String(monitorName))
    }
    cmd.push(String(degrees))
    runMonitorAction(cmd)
  }

  function setTextSizePx(px) {
    var clamped = Math.max(9, Math.min(20, Math.round(Number(px) || 12)))
    Quickshell.execDetached(["omarchy-display-text-size", String(clamped)])
  }

  property var monitorHdrMap: ({})
  property int hdrAutoMode: 0
  property double hdrUserEditUntil: 0
  property var hdrPrefs: ({
    cm: "hdredid",
    sdrMaxLuminance: 220,
    sdrMinLuminance: 0.005,
    sdrBrightness: 1.0,
    sdrSaturation: 1.0,
    sdrEotf: "gamma22"
  })

  function refreshHdr() {
    if (!hdrProbeProc.running) hdrProbeProc.running = true
    if (!hdrAutoProbeProc.running) hdrAutoProbeProc.running = true
  }

  function applyMonitorHdr(mon, opts) {
    if (!mon || !mon.name) return
    var monName = String(mon.name).trim()
    if (!/^[A-Za-z0-9._-]+$/.test(monName)) return
    var info = monitorHdrMap[monName] || ({})
    var prefs = Object.assign({}, hdrPrefs, opts || ({}))
    var wantOn = opts && opts.enabled !== undefined ? !!opts.enabled : true
    var mode = String(mon.currentRes || "") + "@" + String(mon.refreshWhole || "")
    if (!/^\d+x\d+@\d+(?:\.\d+)?$/.test(mode)) return
    var scaleNum = Number(mon.scale || 1)
    if (!isFinite(scaleNum) || scaleNum <= 0 || scaleNum > 8) scaleNum = 1
    var scale = String(scaleNum)
    var pos = (info.x !== undefined && info.y !== undefined) ? (String(Math.round(Number(info.x))) + "x" + String(Math.round(Number(info.y)))) : "auto"
    if (!/^(?:auto|-?\d+x-?\d+)$/.test(pos)) pos = "auto"
    var lua = ""
    hdrUserEditUntil = Date.now() + 1400
    var mapCopy = Object.assign({}, monitorHdrMap)
    if (wantOn) {
      var useEdid = (prefs.cm === "hdredid") && (info.chroma !== false)
      var cm = useEdid ? "hdredid" : "hdr"
      var maxLum = Math.max(80, Math.min(400, Math.round(Number(prefs.sdrMaxLuminance || 220))))
      var minLum = Math.max(0.0, Math.min(0.2, Number(prefs.sdrMinLuminance !== undefined ? prefs.sdrMinLuminance : 0.005)))
      var bright = Math.max(0.6, Math.min(2.0, Math.round(Number(prefs.sdrBrightness || 1.0) * 100) / 100))
      var sat = Math.max(0.7, Math.min(1.4, Math.round(Number(prefs.sdrSaturation || 1.0) * 100) / 100))
      var eotf = (prefs.sdrEotf === "srgb") ? "srgb" : "gamma22"
      hdrPrefs = {
        cm: cm,
        sdrMaxLuminance: maxLum,
        sdrMinLuminance: minLum,
        sdrBrightness: bright,
        sdrSaturation: sat,
        sdrEotf: eotf
      }
      mapCopy[monName] = Object.assign({}, info, {
        capable: true,
        cm: cm,
        enabled: true,
        sdrMaxLuminance: maxLum,
        sdrMinLuminance: minLum,
        sdrBrightness: bright,
        sdrSaturation: sat
      })
      monitorHdrMap = mapCopy
      if (hdrAutoMode !== 0) {
        hdrAutoMode = 0
        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ render = { cm_auto_hdr = 0 } })"])
      }
      lua = "hl.monitor({ output = \"" + monName + "\", mode = \"" + mode + "\", position = \"" + pos + "\", scale = " + scale
        + ", cm = \"" + cm + "\", bitdepth = 10"
        + ", sdr_max_luminance = " + maxLum
        + ", sdr_min_luminance = " + minLum
        + ", sdrbrightness = " + bright
        + ", sdrsaturation = " + sat
        + ", sdr_eotf = \"" + eotf + "\" })"
    } else {
      mapCopy[monName] = Object.assign({}, info, {
        cm: "srgb",
        enabled: false,
        sdrMaxLuminance: 80,
        sdrMinLuminance: 0.2,
        sdrBrightness: 1.0,
        sdrSaturation: 1.0
      })
      monitorHdrMap = mapCopy
      lua = "hl.monitor({ output = \"" + monName + "\", mode = \"" + mode + "\", position = \"" + pos + "\", scale = " + scale
        + ", cm = \"srgb\", bitdepth = 8, sdr_max_luminance = 80, sdr_min_luminance = 0.2, sdrbrightness = 1, sdrsaturation = 1, sdr_eotf = \"default\" })"
    }
    runMonitorAction(["hyprctl", "eval", lua])
    hdrSettleTimer.restart()
  }

  function setHdrAutoMode(mon, modeVal) {
    var v = Math.max(0, Math.min(2, Math.round(Number(modeVal) || 0)))
    hdrAutoMode = v
    Quickshell.execDetached(["hyprctl", "eval", "hl.config({ render = { cm_auto_hdr = " + String(v) + " } })"])
    if (mon && mon.name) {
      var info = monitorHdrMap[mon.name] || ({})
      if (info.enabled) applyMonitorHdr(mon, { enabled: false })
      else hdrSettleTimer.restart()
    } else {
      hdrSettleTimer.restart()
    }
  }

  function toggleMonitorHdr(mon, enable) {
    if (!mon || !mon.name) return
    if (!enable && hdrAutoMode !== 0) {
      hdrAutoMode = 0
      Quickshell.execDetached(["hyprctl", "eval", "hl.config({ render = { cm_auto_hdr = 0 } })"])
    }
    applyMonitorHdr(mon, { enabled: !!enable })
  }

  function resetMonitorHdrPrefs(mon) {
    var defaults = {
      cm: "hdredid",
      sdrMaxLuminance: 220,
      sdrMinLuminance: 0.005,
      sdrBrightness: 1.0,
      sdrSaturation: 1.0,
      sdrEotf: "gamma22"
    }
    hdrPrefs = defaults
    if (mon && mon.name) applyMonitorHdr(mon, Object.assign({ enabled: true }, defaults))
  }

  // =========================================================================
  // NETWORK & WI-FI STATE
  // =========================================================================
  readonly property bool nmAvailable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property var netDevices: Networking.devices ? Networking.devices.values : []
  readonly property var wifiDevice: {
    for (var i = 0; i < netDevices.length; i++) {
      if (netDevices[i] && netDevices[i].type === DeviceType.Wifi) return netDevices[i]
    }
    return null
  }
  readonly property bool wifiEnabled: nmAvailable ? !!Networking.wifiEnabled : false
  readonly property var wifiRawNetworks: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
  readonly property var wifiRows: Model.wifiNetworkRows(wifiRawNetworks)
  readonly property var connectedWifiRow: {
    for (var i = 0; i < wifiRows.length; i++) {
      if (wifiRows[i].connected) return wifiRows[i]
    }
    return null
  }
  readonly property string connectedWifiSsid: connectedWifiRow ? connectedWifiRow.ssid : ""
  property var netInfo: ({})
  property string dnsProvider: "DHCP"
  property string netBandCurrent: ""
  property string netBandSelected: "auto"
  property var netBandAvailable: []
  property bool netBandBusy: false
  property string wifiPasswordSsid: ""
  property string wifiPasswordText: ""
  readonly property bool vpnActive: {
    var iface = String(netInfo.iface || "")
    return iface.indexOf("amn") === 0 || iface.indexOf("tun") === 0 || iface.indexOf("wg") === 0 || iface.indexOf("tailscale") === 0
  }
  readonly property bool isEthernetActive: String(netInfo.type || "").toLowerCase() === "ethernet"
  readonly property string wifiCardTitle: {
    if (vpnActive) return "VPN · " + String(netInfo.iface || "tun")
    if (isEthernetActive) return "Ethernet"
    return "Wi-Fi"
  }
  readonly property string wifiCardGlyph: {
    if (vpnActive) return "󰖂"
    if (isEthernetActive) return "󰈀"
    return wifiEnabled ? (connectedWifiRow ? connectedWifiRow.glyph : "󰤨") : "󰤭"
  }
  readonly property string wifiSubtitle: {
    if (vpnActive) {
      var vip = String(netInfo.ip || "")
      var vping = Number(netInfo.internet_ping_ms || -1)
      return (vip || tr("net.active")) + (vping > 0 ? " · " + tr("common.ms", Math.round(vping)) : "")
    }
    if (isEthernetActive) {
      var eip = String(netInfo.ip || "")
      var eping = Number(netInfo.internet_ping_ms || -1)
      return (eip || tr("common.connected")) + (eping > 0 ? " · " + tr("common.ms", Math.round(eping)) : "")
    }
    if (!wifiEnabled) return tr("common.off")
    if (connectedWifiSsid) return connectedWifiSsid
    return tr("common.on")
  }
  readonly property bool netBandPinned: netBandSelected !== "auto" && netBandSelected !== ""
  readonly property bool canSelectNetBand: String(netInfo.type || "") === "wifi" && (netBandAvailable.length > 1 || netBandPinned)

  function toggleWifi() {
    if (!nmAvailable) return
    Networking.wifiEnabled = !Networking.wifiEnabled
    Qt.callLater(refreshNetwork)
  }

  function connectWifiRow(row) {
    if (!row || !row.netObj) return
    if (row.connected) {
      if (typeof row.netObj.disconnect === "function") row.netObj.disconnect()
      else Quickshell.execDetached(["omarchy-network-wifi", "disconnect"])
      return
    }
    if (row.secure && !row.known) {
      if (wifiPasswordSsid === row.ssid) {
        wifiPasswordSsid = ""
        wifiPasswordText = ""
      } else {
        wifiPasswordSsid = row.ssid
        wifiPasswordText = ""
      }
      return
    }
    if (typeof row.netObj.connect === "function") row.netObj.connect()
    else Quickshell.execDetached(["nmcli", "device", "wifi", "connect", "--", String(row.ssid)])
  }

  function forgetWifiRow(row) {
    if (!row || !row.ssid) return
    Quickshell.execDetached(["omarchy-network-wifi", "forget", "--ssid", "--", String(row.ssid)])
    Qt.callLater(refreshNetwork)
  }

  function submitWifiPassword(row, password) {
    if (!row || !row.ssid || !password) return
    wifiPasswordSsid = ""
    wifiPasswordText = ""
    if (row.netObj && typeof row.netObj.connectWithPsk === "function") {
      row.netObj.connectWithPsk(password)
      return
    }
    if (row.netObj && typeof row.netObj.connect === "function") row.netObj.connect()
  }

  function setDnsProvider(provider) {
    if (!provider) return
    if (provider === "Custom") {
      root.close()
      Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "omarchy-dns Custom"])
      return
    }
    dnsProvider = provider
    Quickshell.execDetached(["omarchy-dns", provider])
  }

  function setNetBand(band) {
    if (!band || netBandActionProc.running) return
    netBandBusy = true
    netBandSelected = String(band)
    netBandActionProc.command = ["omarchy-network-wifi", "band", String(band)]
    netBandActionProc.running = true
  }

  function toggleNetBandAuto() {
    if (netBandSelected !== "auto") {
      setNetBand("auto")
    } else {
      var target = netBandCurrent || (netBandAvailable.length > 0 ? String(netBandAvailable[0]) : "5")
      setNetBand(target)
    }
  }

  function openSpeedTest() {
    var conn = String(netInfo.ssid || (isEthernetActive ? "Ethernet" : "Wi-Fi"))
    root.close()
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.speedtest", JSON.stringify({ connection: conn })])
  }

  function openWifiQr() {
    var payload = ({})
    if (String(netInfo.type || "") === "wifi" && netInfo.iface) {
      payload.iface = String(netInfo.iface)
      if (netInfo.ssid) payload.ssid = String(netInfo.ssid)
    } else if (connectedWifiSsid) {
      payload.ssid = String(connectedWifiSsid)
    }
    root.close()
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.wifiqr", JSON.stringify(payload)])
  }

  function copyTextToClipboard(val) {
    var s = String(val || "")
    if (!s) return
    if (clipboardCopyProc.running) {
      clipboardCopyProc.queuedPayload = s
      return
    }
    clipboardCopyProc.payload = s
    clipboardCopyProc.stdinEnabled = true
    clipboardCopyProc.running = true
  }

  function copyNetText(val) {
    var s = String(val || "").trim()
    if (!s) return
    copyTextToClipboard(s)
  }

  readonly property string wifiInfoScript: pluginDir + "/scripts/wifi_info.py"
  property string wifiDetailSsid: ""
  property var wifiDetail: ({})
  property string wifiDetailPsk: ""
  property bool wifiDetailPskPendingCopy: false

  function openWifiDetail(ssid) {
    var s = String(ssid || "").trim()
    if (!s) return
    wifiDetailPsk = ""
    wifiDetailPskPendingCopy = false
    navigateTo("wifi-detail", { wifiSsid: s })
  }

  function fetchWifiDetailPsk(copyAfter) {
    var uuid = String(wifiDetail && wifiDetail.uuid ? wifiDetail.uuid : "").trim()
    if (!/^[0-9a-fA-F-]{8,64}$/.test(uuid)) return
    if (wifiDetailPsk !== "") {
      if (copyAfter) copyNetText(wifiDetailPsk)
      return
    }
    wifiDetailPskPendingCopy = !!copyAfter
    if (wifiPskProc.running) wifiPskProc.running = false
    wifiPskProc.command = ["/usr/bin/python3", root.wifiInfoScript, "get-psk", uuid]
    wifiPskProc.running = true
  }

  function clearWifiDetailSecrets() {
    wifiDetailPsk = ""
    wifiDetailPskPendingCopy = false
    wifiDetail = ({})
    wifiDetailSsid = ""
  }

  function setWifiDetailAutoConnect(enabled) {
    var uuid = String(wifiDetail && wifiDetail.uuid ? wifiDetail.uuid : "")
    if (!uuid || wifiDetailProc.running) return
    wifiDetailProc.command = ["/usr/bin/python3", root.wifiInfoScript, "set-autoconnect", uuid, enabled ? "yes" : "no", wifiDetailSsid]
    wifiDetailProc.running = true
  }

  function setWifiDetailMetered(enabled) {
    var uuid = String(wifiDetail && wifiDetail.uuid ? wifiDetail.uuid : "")
    if (!uuid || wifiDetailProc.running) return
    wifiDetailProc.command = ["/usr/bin/python3", root.wifiInfoScript, "set-metered", uuid, enabled ? "yes" : "no", wifiDetailSsid]
    wifiDetailProc.running = true
  }

  function toggleWifiDetailConnection() {
    var s = wifiDetailSsid
    if (!s) return
    for (var i = 0; i < wifiRows.length; i++) {
      if (wifiRows[i].ssid === s) {
        connectWifiRow(wifiRows[i])
        Qt.callLater(function() { if (root.currentPage === "wifi-detail") root.openWifiDetail(s) })
        return
      }
    }
    if (wifiDetail && wifiDetail.connected) {
      Quickshell.execDetached(["omarchy-network-wifi", "disconnect"])
    } else {
      var uuid = String(wifiDetail && wifiDetail.uuid ? wifiDetail.uuid : "").trim()
      if (/^[0-9a-fA-F-]{8,64}$/.test(uuid)) {
        Quickshell.execDetached(["nmcli", "connection", "up", "uuid", "--", uuid])
      } else {
        Quickshell.execDetached(["nmcli", "connection", "up", "id", "--", s])
      }
    }
    root.currentPage = "wifi"
  }

  function forgetWifiDetail() {
    var s = wifiDetailSsid
    if (!s) return
    Quickshell.execDetached(["omarchy-network-wifi", "forget", "--ssid", "--", s])
    wifiDetail = ({})
    wifiDetailSsid = ""
    currentPage = "wifi"
    Qt.callLater(refreshNetwork)
  }

  // =========================================================================
  // BLUETOOTH STATE
  // =========================================================================
  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property bool btEnabled: btAdapter ? !!btAdapter.enabled : false
  readonly property bool btDiscovering: btAdapter ? !!btAdapter.discovering : false
  readonly property var btDevicesRaw: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var btGroups: Model.bluetoothDeviceLists(btDevicesRaw, tr("bt.device"))
  readonly property var btConnected: btGroups.connected || []
  readonly property var btPaired: btGroups.paired || []
  readonly property var btDiscovered: btGroups.discovered || []
  property var btPending: ({})
  readonly property string btInfoScript: pluginDir + "/scripts/bt_info.py"
  property var btDetails: ({})

  onBtConnectedChanged: {
    if (opened && currentPage === "bluetooth") refreshBtInfo()
  }

  function refreshBtInfo() {
    if (!btEnabled) {
      btDetails = ({})
      return
    }
    var args = ["/usr/bin/python3", root.btInfoScript]
    for (var i = 0; i < btConnected.length; i++) {
      if (btConnected[i] && btConnected[i].address) args.push(String(btConnected[i].address))
    }
    if (btInfoProc.running) btInfoProc.running = false
    btInfoProc.command = args
    btInfoProc.running = true
  }

  function setBtTrusted(address, trusted) {
    var mac = String(address || "").trim()
    if (!mac) return
    Quickshell.execDetached(["bluetoothctl", trusted ? "trust" : "untrust", mac])
    btTrustRefreshTimer.restart()
  }

  Timer {
    id: btTrustRefreshTimer
    interval: 450
    repeat: false
    onTriggered: root.refreshBtInfo()
  }

  Process {
    id: btInfoProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "{}"))
          if (parsed && typeof parsed === "object") root.btDetails = parsed
        } catch (e) {}
      }
    }
  }

  readonly property string btSubtitle: {
    if (!btAdapter) return tr("bt.noAdapter")
    if (!btEnabled) return tr("common.off")
    if (btConnected.length === 1) return btConnected[0].name
    if (btConnected.length > 1) return tr("bt.deviceCount", btConnected.length)
    return tr("common.on")
  }

  function toggleBluetooth() { if (btAdapter) btAdapter.enabled = !btAdapter.enabled }

  function toggleBtScan() {
    if (!btAdapter || !btAdapter.enabled) return
    Quickshell.execDetached(["bluetoothctl", btDiscovering ? "--timeout=1" : "--timeout=15", "scan", btDiscovering ? "off" : "on"])
  }

  function toggleBtDevice(row) {
    if (!row || !row.address) return
    var action = row.connected ? "disconnect" : (row.paired ? "connect" : "pair")
    var copy = Object.assign({}, btPending)
    copy[row.address] = row.connected ? tr("bt.disconnecting") : tr("bt.connecting")
    btPending = copy
    btPendingClearTimer.restart()
    Quickshell.execDetached(["omarchy-bluetooth-device", action, row.address])
  }

  function forgetBtDevice(row) {
    if (!row || !row.address) return
    var copy = Object.assign({}, btPending)
    copy[row.address] = tr("bt.disconnecting")
    btPending = copy
    btPendingClearTimer.restart()
    Quickshell.execDetached(["omarchy-bluetooth-device", "forget", row.address])
  }

  Timer {
    id: btPendingClearTimer
    interval: 4500
    repeat: false
    onTriggered: root.btPending = ({})
  }

  // =========================================================================
  // FOCUS (DND), NIGHT LIGHT, STAY AWAKE, POWER & MEDIA
  // =========================================================================
  property bool dndEnabled: false
  property bool nightlightEnabled: false
  property int nightlightTemp: 6500
  property double nightlightUserEditUntil: 0
  property int nightlightPendingTemp: -1
  property bool stayAwake: false

  function toggleDnd() {
    dndEnabled = !dndEnabled
    Quickshell.execDetached(["omarchy-shell", "notifications", "setDnd", dndEnabled ? "true" : "false"])
  }

  function applyNightlightCommand(tempK) {
    var t = Math.round(Number(tempK) || 6500)
    nightlightUserEditUntil = Date.now() + 2600
    if (nightlightApplyProc.running) {
      nightlightPendingTemp = t
      return
    }
    var script = ""
    if (t >= 6000) {
      script =
        "hyprctl hyprsunset temperature 6500 >/dev/null 2>&1 || true; " +
        "hyprctl hyprsunset identity >/dev/null 2>&1 || true; " +
        "omarchy-shell -q nightlight refresh >/dev/null 2>&1 || true"
    } else {
      // Self-heal if hyprsunset is missing OR has a stale/dead socket, without spawning duplicates.
      script =
        "if ! hyprctl hyprsunset temperature >/dev/null 2>&1; then " +
        "  pkill -u \"$USER\" -x hyprsunset >/dev/null 2>&1 || true; " +
        "  sleep 0.15; " +
        "  setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & " +
        "  for _ in 1 2 3 4 5 6 7 8 9 10; do " +
        "    sleep 0.2; " +
        "    hyprctl hyprsunset temperature >/dev/null 2>&1 && break; " +
        "  done; " +
        "fi; " +
        "hyprctl hyprsunset temperature " + t + " >/dev/null 2>&1 || true; " +
        "omarchy-shell -q nightlight refresh >/dev/null 2>&1 || true"
    }
    nightlightApplyProc.command = ["bash", "-lc", script]
    nightlightApplyProc.running = true
  }

  function toggleNightlight() {
    var enable = !nightlightEnabled
    var target = enable ? (nightlightTemp < 6000 && nightlightTemp >= 2500 ? nightlightTemp : 4000) : 6500
    nightlightEnabled = enable
    nightlightTemp = target
    applyNightlightCommand(target)
  }

  function setNightlightTemp(tempK) {
    var t = Math.max(2500, Math.min(5500, Math.round(Number(tempK) || 4000)))
    nightlightEnabled = true
    nightlightTemp = t
    applyNightlightCommand(t)
  }

  readonly property string killProcScript: pluginDir + "/scripts/kill_proc.py"

  function killProcess(pid, startTime, name) {
    var p = Math.round(Number(pid) || 0)
    var st = String(startTime || "").trim()
    var nm = String(name || "")
    if (p <= 1 || !/^\d+$/.test(st) || nm === "") return
    Quickshell.execDetached(["/usr/bin/python3", root.killProcScript, String(p), st, nm])
  }

  function toggleStayAwake() {
    stayAwake = !stayAwake
    Quickshell.execDetached(["omarchy-shell", "idle", stayAwake ? "disable" : "enable"])
  }

  readonly property bool batteryPresent: !!(UPower.displayDevice && UPower.displayDevice.isPresent)
  readonly property int batteryPercent: {
    var d = UPower.displayDevice
    if (!d || !d.isPresent) return 0
    var p = Number(d.percentage || 0)
    return Math.round(p <= 1 && p > 0 ? p * 100 : p)
  }
  readonly property bool batteryCharging: !!(UPower.displayDevice && UPower.displayDevice.isPresent && !UPower.onBattery)
  property var powerProfiles: ["power-saver", "balanced", "performance"]
  property string activePowerProfile: "performance"
  readonly property string sysMetricsScript: pluginDir + "/scripts/sys_metrics.py"
  property var sysMetrics: ({
    cpu: { percent: 0, temp: -1, freqGhz: 0, load1: 0, cores: [] },
    gpu: { available: false, name: "", percent: 0, temp: -1, vramUsedGb: 0, vramTotalGb: 0, vramPercent: 0, powerW: 0, powerLimitW: 0, clockMhz: 0 },
    ram: { usedGb: 0, cachedGb: 0, totalGb: 0, percent: 0, cachedPercent: 0 },
    disk: {
      usedGb: 0, availGb: 0, totalGb: 0, percent: 0, fsType: "", model: "", temp: -1,
      readKbps: 0, writeKbps: 0, readMbps: 0, writeMbps: 0,
      readIops: 0, writeIops: 0, iops: 0,
      readLatencyMs: 0, writeLatencyMs: 0, latencyMs: 0,
      busyPercent: 0, queueDepth: 0, mounts: []
    },
    net: { rxKbps: 0, txKbps: 0 },
    uptime: "",
    cpuModel: "",
    topProcesses: []
  })
  readonly property int sysHistoryCapacity: 48
  property var sysCpuHistory: []
  property var sysGpuHistory: []
  property var sysNetRxHistory: []
  property var sysNetTxHistory: []
  property var sysDiskReadHistory: []
  property var sysDiskWriteHistory: []
  property int sysHistoryVersion: 0
  readonly property string sysStreamDesiredMode: !opened ? "idle" : (currentPage === "system" ? "full" : "open")

  function pushRingSample(arr, value, cap) {
    var v = Number(value)
    if (!isFinite(v)) v = 0
    var next = Array.isArray(arr) ? arr.slice() : []
    if (next.length === 0) {
      for (var i = 0; i < cap - 1; i++) next.push(0)
      next.push(v)
      return next
    }
    next.push(v)
    if (next.length > cap) next = next.slice(next.length - cap)
    return next
  }

  function ingestSysMetricsLine(raw) {
    try {
      var parsed = JSON.parse(String(raw || "{}"))
      if (!parsed || typeof parsed !== "object" || !parsed.cpu) return
      var prev = root.sysMetrics || ({})
      if (parsed.topProcesses === undefined && Array.isArray(prev.topProcesses)) {
        parsed.topProcesses = prev.topProcesses
      }
      if (parsed.topProcessesMem === undefined && Array.isArray(prev.topProcessesMem)) {
        parsed.topProcessesMem = prev.topProcessesMem
      }
      if (!parsed.cpuModel && prev.cpuModel) {
        parsed.cpuModel = prev.cpuModel
      }
      root.sysMetrics = parsed
      var cap = root.sysHistoryCapacity
      root.sysCpuHistory = pushRingSample(root.sysCpuHistory, parsed.cpu ? parsed.cpu.percent : 0, cap)
      root.sysGpuHistory = pushRingSample(root.sysGpuHistory, parsed.gpu && parsed.gpu.available ? parsed.gpu.percent : 0, cap)
      root.sysNetRxHistory = pushRingSample(root.sysNetRxHistory, parsed.net ? parsed.net.rxKbps : 0, cap)
      root.sysNetTxHistory = pushRingSample(root.sysNetTxHistory, parsed.net ? parsed.net.txKbps : 0, cap)
      root.sysDiskReadHistory = pushRingSample(root.sysDiskReadHistory, parsed.disk ? parsed.disk.readKbps : 0, cap)
      root.sysDiskWriteHistory = pushRingSample(root.sysDiskWriteHistory, parsed.disk ? parsed.disk.writeKbps : 0, cap)
      root.sysHistoryVersion = root.sysHistoryVersion + 1
    } catch (e) {}
  }

  function syncSysStreamMode() {
    if (!sysStreamProc.running) return
    sysStreamProc.write(root.sysStreamDesiredMode + "\n")
  }

  onSysStreamDesiredModeChanged: syncSysStreamMode()

  readonly property string sysCardSummary: {
    var parts = []
    if (batteryPresent) {
      parts.push((batteryCharging ? "󰂄 " : "󰁹 ") + batteryPercent + "%")
    } else if (sysMetrics && sysMetrics.gpu && sysMetrics.gpu.available && Number(sysMetrics.gpu.powerW || 0) > 0) {
      parts.push(Math.round(Number(sysMetrics.gpu.powerW)) + "W")
    }
    if (sysMetrics && sysMetrics.gpu && sysMetrics.gpu.available && sysMetrics.disk && Number(sysMetrics.disk.totalGb || 0) > 0) {
      parts.push(tr("sys.disk", Math.round(Number(sysMetrics.disk.percent || 0))))
    }
    if (sysMetrics && sysMetrics.uptime) {
      parts.push(tr("sys.uptime", String(sysMetrics.uptime)))
    }
    return parts.join(" · ")
  }
  readonly property var powerProfileItems: {
    var out = []
    for (var i = 0; i < powerProfiles.length; i++) {
      var p = String(powerProfiles[i])
      out.push({ label: powerLabel(p), value: p, icon: Model.profileIcon(p) })
    }
    return out
  }

  function formatMetricPctTemp(pct, temp) {
    var p = Math.round(Number(pct || 0))
    var t = Number(temp)
    return t > 0 ? (p + "% " + Math.round(t) + "°C") : (p + "%")
  }

  function openBtop() {
    root.close()
    Quickshell.execDetached(["omarchy-launch-tui", "btop"])
  }

  function setPowerProfile(profile) {
    if (!profile) return
    activePowerProfile = profile
    var mode = (batteryPresent && UPower.onBattery) ? "battery" : "ac"
    Quickshell.execDetached(["omarchy-powerprofiles-set", mode, profile])
  }

  readonly property var mprisPlayers: {
    var raw = Mpris.players ? Mpris.players.values : []
    var list = []
    for (var i = 0; i < raw.length; i++) {
      var p = raw[i]
      if (p && (p.trackTitle || p.trackArtist || p.isPlaying || p.canPlay)) list.push(p)
    }
    return list
  }
  readonly property bool hasMedia: mprisPlayers.length > 0
  property string selectedMprisKey: ""
  function singleLineText(s) {
    return String(s || "").replace(/\s+/g, " ").trim()
  }

  // --- Exclusive playback: pause other players when one starts playing ---
  function isMprisProxyPlayer(p) {
    if (!p) return false
    var dbus = String(p.dbusName || "").toLowerCase()
    var desktop = String(p.desktopEntry || "").toLowerCase()
    return dbus.indexOf("playerctld") !== -1 || desktop === "playerctld"
  }

  function mprisPlayerKey(p) {
    if (!p) return ""
    return String(p.dbusName || p.uniqueId || p.desktopEntry || p.identity || "")
  }

  readonly property var selectedMediaPlayer: {
    var list = root.mprisPlayers || []
    if (list.length === 0) return null
    var want = String(root.selectedMprisKey || "")
    if (want !== "") {
      for (var i = 0; i < list.length; i++) {
        if (root.mprisPlayerKey(list[i]) === want) return list[i]
      }
    }
    for (var j = 0; j < list.length; j++) {
      if (list[j].isPlaying) return list[j]
    }
    return list[0]
  }

  readonly property var mediaPlayerChoices: {
    var list = root.mprisPlayers || []
    var out = []
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      var key = root.mprisPlayerKey(p)
      if (key === "") continue
      var label = root.singleLineText(p.identity || p.desktopEntry || p.dbusName || root.tr("media.player"))
      out.push({ label: label || root.tr("media.player"), value: key })
    }
    return out
  }

  readonly property var mprisPlayingKeyList: {
    var raw = Mpris.players ? Mpris.players.values : []
    var list = []
    for (var i = 0; i < raw.length; i++) {
      var p = raw[i]
      if (p && p.isPlaying && !isMprisProxyPlayer(p)) {
        var key = mprisPlayerKey(p)
        if (key !== "" && list.indexOf(key) === -1) list.push(key)
      }
    }
    return list
  }
  property var _lastMprisPlayingKeys: null
  property bool _mprisExclusiveArmed: false

  // Let Mpris populate on startup before watching for new playbacks, so players
  // already running when the shell starts are not paused.
  Timer {
    interval: 1500
    running: true
    repeat: false
    onTriggered: {
      root._lastMprisPlayingKeys = root.mprisPlayingKeyList.slice()
      root._mprisExclusiveArmed = true
    }
  }

  onMprisPlayingKeyListChanged: {
    if (!root._mprisExclusiveArmed) return
    var current = mprisPlayingKeyList
    var prev = root._lastMprisPlayingKeys || []
    root._lastMprisPlayingKeys = current.slice()
    if (!root.pauseOtherPlayersEnabled) return

    var started = []
    for (var i = 0; i < current.length; i++) {
      if (prev.indexOf(current[i]) === -1) started.push(current[i])
    }
    if (started.length === 0) return

    // If more than one player starts in the same snapshot, the last one wins.
    var winnerKey = started[started.length - 1]
    var raw = Mpris.players ? Mpris.players.values : []
    for (var j = 0; j < raw.length; j++) {
      var p = raw[j]
      if (!p || !p.isPlaying || isMprisProxyPlayer(p)) continue
      if (mprisPlayerKey(p) === winnerKey) continue
      if (p.canPause) p.pause()
      else if (p.canTogglePlaying) p.togglePlaying()
      else if (p.canControl) p.isPlaying = false
    }
  }

  // =========================================================================
  // REFRESH, WATCHERS & BACKGROUND PROCESSES (ZERO-BLOCKING OPEN)
  // =========================================================================
  function refreshMonitor() { if (!monitorStateProc.running) monitorStateProc.running = true }
  function refreshPower() { if (!profilesProc.running) profilesProc.running = true }
  function refreshToggles() { if (!togglesProbeProc.running) togglesProbeProc.running = true }
  function refreshNetStatusOnly() { if (!netStatusProc.running) netStatusProc.running = true }
  function refreshNetwork() {
    if (!netStatusProc.running) netStatusProc.running = true
    if (!dnsStatusProc.running) dnsStatusProc.running = true
    if (!netBandProc.running) netBandProc.running = true
    if (opened && currentPage === "wifi" && wifiDevice) wifiDevice.scannerEnabled = true
  }
  function refreshMainVisible() {
    refreshToggles()
    refreshNetStatusOnly()
    root.refreshWeather(false)
    root.refreshCalendar(false)
    if (root.isSectionEnabled("todoist")) root.refreshTodoist()
    if (root.isSectionEnabled("docker")) root.refreshDocker()
    if (root.isSectionEnabled("tailscale")) root.refreshTailscale()
    if (root.isSectionEnabled("homeassistant")) root.refreshHomeAssistant()
    root.refreshUpdates(false)
  }
  function warmInitialCache() {
    refreshMonitor()
    refreshToggles()
    refreshNetStatusOnly()
    resolveVolumeSink()
    root.refreshUpdates(false)
  }

  Timer {
    id: closeResetTimer
    interval: 150
    repeat: false
    onTriggered: {
      if (root.opened) return
      root.resetNavHistory()
      root._prevPage = "main"
      root.currentPage = "main"
    }
  }

  onOpenedChanged: {
    if (opened) {
      closeResetTimer.stop()
      resetNavHistory()
      if (currentPage !== "main") {
        _prevPage = "main"
        currentPage = "main"
      }
      pageSlideAnim.stop()
      mainFlickable.x = 0
      mainFlickable.opacity = 1
      mainFlickable.contentY = 0
      subPageColumn.x = 0
      subPageColumn.opacity = 1
      subPageBody.x = 0
      subPageBody.opacity = 1
      root.widgetTextInputFocused = false
      selectedMonitorName = ""
      wifiPasswordSsid = ""
      wifiPasswordText = ""
      lsEditingAlias = false
      // Paint immediately from live streaming cache with zero frame-1 subprocesses.
      openRefreshTimer.restart()
    } else {
      openRefreshTimer.stop()
      Quickshell.execDetached(["sony-headphonesctl", "panel-close"])
      clearWifiDetailSecrets()
      wifiPasswordSsid = ""
      wifiPasswordText = ""
      if (wifiDevice) wifiDevice.scannerEnabled = false
      closeResetTimer.restart()
    }
  }

  onCurrentPageChanged: {
    var prev = _prevPage
    _prevPage = currentPage
    if (prev === "devices" && currentPage !== "devices") {
      Quickshell.execDetached(["sony-headphonesctl", "panel-close"])
    }
    if (currentPage !== "wifi-detail") {
      wifiDetailPsk = ""
      wifiDetailPskPendingCopy = false
      wifiDetail = ({})
    }
    if (!opened) return
    if (prev !== currentPage) {
      var target = currentPage === "main"
        ? mainFlickable
        : (prev === "main" ? subPageColumn : subPageBody)
      activePageContainer.runPageTransition(target, navDirection)
    }
    if (currentPage !== "wifi" && wifiDevice) wifiDevice.scannerEnabled = false
    if (currentPage === "system") {
      if (batteryPresent) refreshPower()
    } else if (currentPage === "devices") {
      root.refreshHeadsetState(true)
    } else if (currentPage === "display" || currentPage === "display-hdr") {
      refreshMonitor()
      refreshHdr()
    } else if (currentPage === "audio") {
      refreshAudioAvailability()
    } else if (currentPage === "wifi") {
      refreshNetwork()
    } else if (currentPage === "bluetooth") {
      refreshBtInfo()
    } else if (currentPage === "localsend") {
      refreshLocalSend()
      if (lsRunning) scanLocalSend()
    }
  }

  // Warm cached state once shortly after shell startup so even the first click is instant.
  Timer {
    id: startupWarmTimer
    interval: 900
    running: true
    repeat: false
    onTriggered: root.warmInitialCache()
  }

  // Deferred refresh after opening so click-to-paint has zero fork/D-Bus overhead.
  Timer {
    id: openRefreshTimer
    interval: 140
    repeat: false
    onTriggered: if (root.opened && root.currentPage === "main") root.refreshMainVisible()
  }

  // Safety backoff restart if the telemetry stream process ever exits unexpectedly.
  Timer {
    id: sysStreamRestartTimer
    interval: 5000
    repeat: false
    onTriggered: if (!sysStreamProc.running) sysStreamProc.running = true
  }

  // Live network telemetry tick while Wi-Fi sub-page is open.
  Timer {
    interval: 2000
    running: root.opened && root.currentPage === "wifi"
    repeat: true
    onTriggered: root.refreshNetStatusOnly()
  }

  // Light periodic sync for active page state while open.
  Timer {
    interval: 5000
    running: root.opened
    repeat: true
    onTriggered: {
      root.refreshToggles()
      if (root.currentPage === "main" || root.currentPage === "wifi") root.refreshNetStatusOnly()
      if (root.currentPage === "display") root.refreshMonitor()
    }
  }

  Timer {
    interval: 600
    running: root.opened && (root.currentPage === "localsend" || root.lsActiveTransfers.length > 0)
    repeat: true
    onTriggered: root.refreshLocalSend()
  }

  Timer {
    id: monitorSettleTimer
    interval: 350
    repeat: false
    onTriggered: root.refreshMonitor()
  }

  Timer {
    id: hdrSettleTimer
    interval: 1500
    repeat: false
    onTriggered: root.refreshHdr()
  }

  Timer {
    interval: 15000
    running: true
    repeat: true
    onTriggered: root.resolveVolumeSink()
  }

  Timer {
    interval: 400
    running: root.lsPrimaryToast !== null
    repeat: true
    triggeredOnStart: true
    onTriggered: { if (!notifProbeProc.running) notifProbeProc.running = true }
  }

  FileView {
    id: lsStateWatcher
    path: Quickshell.env("XDG_RUNTIME_DIR")
      ? (Quickshell.env("XDG_RUNTIME_DIR") + "/localsend-drop/state.json")
      : (root.homeDir + "/.local/state/localsend-drop/runtime/state.json")
    watchChanges: true
    printErrors: false
    onLoaded: {
      var raw = text()
      if (raw && raw.trim() !== "") root.applyLocalSendJson(raw)
    }
    onFileChanged: reload()
  }

  FileView {
    id: notifLiveWatcher
    path: root.homeDir + "/.local/state/omarchy/notifications/live.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.updateNotifOffsetFromLiveJson(text())
    onFileChanged: reload()
  }

  FileView {
    id: dndFileWatcher
    path: root.homeDir + "/.local/state/omarchy/notifications/quiet.json"
    watchChanges: true
    printErrors: false
    onLoaded: {
      try {
        var parsed = JSON.parse(text() || "{}")
        if (parsed.doNotDisturb !== undefined) root.dndEnabled = parsed.doNotDisturb === true
        else if (parsed.dnd !== undefined) root.dndEnabled = parsed.dnd === true
      } catch (e) {}
    }
    onFileChanged: reload()
  }

  FileView {
    id: stayAwakeDirWatcher
    path: root.homeDir + "/.local/state/omarchy/indicators"
    watchChanges: true
    printErrors: false
    onFileChanged: root.refreshToggles()
  }

  Process {
    id: notifProbeProc
    command: ["omarchy-shell", "notifications", "probe"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var p = JSON.parse(String(text || "{}"))
          var cnt = Number(p.toasts || 0)
          root.lsProbeToastCount = isFinite(cnt) ? cnt : 0
          if (root.lsProbeToastCount === 0) {
            root.lsLiveToastCount = 0
            root.lsNotifOffsetPx = 0
          } else if (root.lsLiveToastCount === 0) {
            root.lsNotifOffsetPx = Math.min(480, root.lsProbeToastCount * Style.space(116))
          }
        } catch (e) {}
      }
    }
  }

  Process {
    id: volumeSinkProc
    command: ["omarchy-audio-output-sink"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.volumeSinkName = String(text || "").trim()
    }
  }

  Process {
    id: sinkAvailProc
    command: ["omarchy-audio-sink-availability"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.sinkAvailability = Model.parseAvailability(text)
    }
  }

  Process {
    id: sourceAvailProc
    command: ["omarchy-audio-sink-availability", "sources"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.sourceAvailability = Model.parseAvailability(text)
    }
  }

  Process {
    id: audioHwProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "{}"))
          if (parsed && typeof parsed === "object" && parsed.present !== undefined) {
            root.audioHw = parsed
          }
        } catch (e) {}
      }
    }
  }

  Process {
    id: clipboardCopyProc
    property string payload: ""
    property string queuedPayload: ""
    command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
    onStarted: {
      if (stdinEnabled) {
        write(payload)
        payload = ""
        stdinEnabled = false
      }
    }
    onExited: {
      if (queuedPayload !== "") {
        var next = queuedPayload
        queuedPayload = ""
        root.copyTextToClipboard(next)
      }
    }
  }

  Process {
    id: monitorStateProc
    command: ["omarchy-monitor-state"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = Model.parseMonitorState(text)
        root.brightnessAvailable = parsed.brightnessAvailable
        if (!setBrightnessProc.running) root.brightnessPercent = parsed.brightnessPercent
        root.focusedMonitor = parsed.focusedMonitor
        root.monitorScale = parsed.monitorScale
        root.displays = parsed.displays
      }
    }
  }

  Process {
    id: monitorActionProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        root.refreshMonitor()
        monitorSettleTimer.restart()
      }
    }
  }

  Process {
    id: setBrightnessProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        if (root.brightnessSetQueued) {
          root.setBrightness(root.pendingBrightnessPercent, root.pendingBrightnessMonitor)
        } else {
          root.refreshMonitor()
        }
      }
    }
  }

  Process {
    id: netStatusProc
    command: ["omarchy-network-status", "--verbose"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.netInfo = Model.parseKeyValue(text)
    }
  }

  Process {
    id: dnsStatusProc
    command: ["omarchy-dns"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var d = String(text || "").trim()
        if (d) root.dnsProvider = d
      }
    }
  }

  Process {
    id: hdrProbeProc
    command: ["hyprctl", "monitors", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (Date.now() < root.hdrUserEditUntil) return
        try {
          var arr = JSON.parse(String(text || "[]"))
          var map = ({})
          if (Array.isArray(arr)) {
            for (var i = 0; i < arr.length; i++) {
              var m = arr[i]
              if (!m || !m.name) continue
              var hw = m.hardwareDetails || ({})
              var cm = String(m.colorManagementPreset || "srgb").toLowerCase()
              var isHdr = (cm === "hdr" || cm === "hdredid")
              map[String(m.name)] = {
                capable: !!hw.hdr,
                bt2020: !!hw.bt2020,
                chroma: !!hw.chroma,
                cm: cm,
                enabled: isHdr,
                sdrBrightness: Number(m.sdrBrightness || 1.0),
                sdrSaturation: Number(m.sdrSaturation || 1.0),
                sdrMinLuminance: Number(m.sdrMinLuminance !== undefined ? m.sdrMinLuminance : 0.2),
                sdrMaxLuminance: Number(m.sdrMaxLuminance || 80),
                x: Number(m.x || 0),
                y: Number(m.y || 0)
              }
            }
          }
          root.monitorHdrMap = map
        } catch (e) {}
      }
    }
  }

  Process {
    id: hdrAutoProbeProc
    command: ["hyprctl", "getoption", "render:cm_auto_hdr", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var obj = JSON.parse(String(text || "{}"))
          if (obj && obj.int !== undefined) root.hdrAutoMode = Number(obj.int) || 0
        } catch (e) {}
      }
    }
  }

  Process {
    id: wifiDetailProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "{}"))
          if (parsed && typeof parsed === "object" && parsed.ssid) {
            root.wifiDetail = parsed
          }
        } catch (e) {}
      }
    }
  }

  Process {
    id: wifiPskProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "{}"))
          var psk = parsed && parsed.psk ? String(parsed.psk) : ""
          var curUuid = String(root.wifiDetail && root.wifiDetail.uuid ? root.wifiDetail.uuid : "")
          if (psk && parsed.uuid === curUuid && root.opened && root.currentPage === "wifi-detail") {
            if (root.wifiDetailPskPendingCopy) {
              root.wifiDetailPskPendingCopy = false
              root.copyNetText(psk)
            } else {
              root.wifiDetailPsk = psk
            }
          } else {
            root.wifiDetailPskPendingCopy = false
          }
        } catch (e) {
          root.wifiDetailPskPendingCopy = false
        }
      }
    }
  }

  Process {
    id: netBandProc
    command: ["omarchy-network-band"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var kv = Model.parseKeyValue(text)
        var avail = String(kv.available || "").trim()
        var list = avail ? avail.split(/\s+/).filter(function(x) { return x !== "" }) : []
        if (root.netBandBusy && list.length === 0) return
        root.netBandCurrent = String(kv.band || "")
        root.netBandSelected = String(kv.selected || "auto")
        root.netBandAvailable = list
      }
    }
  }

  Process {
    id: netBandActionProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        root.netBandBusy = false
        root.refreshNetwork()
      }
    }
  }

  Process {
    id: profilesProc
    command: ["omarchy-powerprofiles-list", "--active-state"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = Model.parseProfiles(text)
        if (parsed.profiles.length > 0) {
          root.powerProfiles = parsed.profiles
          root.activePowerProfile = parsed.activeProfile
        }
      }
    }
  }

  Process {
    id: sysStreamProc
    command: ["/usr/bin/python3", root.sysMetricsScript, "--stream"]
    running: true
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) { root.ingestSysMetricsLine(line) }
    }
    onRunningChanged: {
      if (running) Qt.callLater(root.syncSysStreamMode)
      else sysStreamRestartTimer.restart()
    }
  }

  Process {
    id: nightlightApplyProc
    onExited: function() {
      if (root.nightlightPendingTemp >= 0) {
        var next = root.nightlightPendingTemp
        root.nightlightPendingTemp = -1
        root.applyNightlightCommand(next)
      }
    }
  }

  Process {
    id: togglesProbeProc
    command: [
      "bash", "-c",
      "dnd=$(omarchy-shell notifications isDnd 2>/dev/null || echo off); " +
      "nl=$(omarchy-shell nightlight status 2>/dev/null || echo '{}'); " +
      "sa=$([[ -f \"$HOME/.local/state/omarchy/indicators/stay-awake\" ]] && echo yes || echo no); " +
      "printf '%s\\n%s\\n%s\\n' \"$dnd\" \"$nl\" \"$sa\""
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").split("\n")
        var dndRaw = String(lines[0] || "").trim()
        if (dndRaw === "on" || dndRaw === "off") root.dndEnabled = (dndRaw === "on")
        if (!nightlightApplyProc.running && Date.now() >= root.nightlightUserEditUntil) {
          try {
            var nlJson = JSON.parse(String(lines[1] || "{}"))
            if (nlJson.enabled !== undefined) root.nightlightEnabled = !!nlJson.enabled
            if (nlJson.temperature) root.nightlightTemp = Number(nlJson.temperature)
          } catch (e) {}
        }
        var saRaw = String(lines[2] || "").trim()
        if (saRaw === "yes" || saRaw === "no") root.stayAwake = (saRaw === "yes")
      }
    }
  }

  Process {
    id: lsDaemonProc
    command: ["/usr/bin/python3", root.lsCliScript, "daemon"]
    running: root.lsWantRunning
    onRunningChanged: {
      if (!running && root.lsRunning) root.refreshLocalSend()
    }
  }

  Timer {
    id: lsStartSettleTimer
    interval: 450
    repeat: false
    onTriggered: root.refreshLocalSend()
  }

  Process {
    id: lsStatusProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyLocalSendJson(text)
    }
  }

  Process {
    id: lsActionProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (String(text || "").trim() !== "") root.applyLocalSendJson(text)
        else root.refreshLocalSend()
      }
    }
  }

  // =========================================================================
  // EXTRA WIDGET PROCESSES, TIMERS & PARSERS
  // =========================================================================
  property double clockNowMs: Date.now()
  property string todoistActionMsg: ""
  property bool todoistActionFailed: false

  Process {
    id: weatherProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyWeatherJson(text)
    }
    stderr: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        root.weatherLoading = false
        if (!root.weatherData && root.weatherError === "") root.weatherError = "unavailable"
      }
    }
  }

  Process {
    id: obsidianProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.obsidianLastOk = !!d.ok
          root.obsidianLastResult = d.ok ? root.tr("obsidian.saved") : String(d.error || "error")
        } catch (e) {
          root.obsidianLastOk = false
          root.obsidianLastResult = "error"
        }
        root.obsidianBusy = false
        obsidianFeedbackTimer.restart()
      }
    }
    onRunningChanged: if (!running) root.obsidianBusy = false
  }

  Timer {
    id: obsidianFeedbackTimer
    interval: 2600
    repeat: false
    onTriggered: { root.obsidianLastResult = ""; root.obsidianLastOk = false }
  }

  Process {
    id: calendarProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.calendarState = {
            ok: !!d.ok,
            error: String(d.error || ""),
            events: Array.isArray(d.events) ? d.events : []
          }
        } catch (e) {
          root.calendarState = ({ ok: false, error: "parse", events: [] })
        }
        root.calendarBusy = false
        root.calendarUpdatedAt = Date.now()
      }
    }
    onRunningChanged: if (!running) root.calendarBusy = false
  }

  Process {
    id: todoistProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          var rawTasks = Array.isArray(d.tasks) ? d.tasks : []
          var pending = root.todoistPendingClose || ({})
          var filtered = []
          for (var i = 0; i < rawTasks.length; i++) {
            var task = rawTasks[i]
            var tid = String(task && task.id || "")
            if (pending[tid]) continue
            filtered.push(task)
          }
          if (!!d.ok && Object.keys(pending).length > 0) {
            var stillPending = Object.assign({}, pending)
            for (var pid in pending) {
              var present = false
              for (var j = 0; j < rawTasks.length; j++) {
                if (String(rawTasks[j] && rawTasks[j].id || "") === String(pid)) { present = true; break }
              }
              if (!present) delete stillPending[pid]
            }
            if (Object.keys(stillPending).length !== Object.keys(pending).length) {
              root.todoistPendingClose = stillPending
            }
          }
          root.todoistState = {
            ok: !!d.ok,
            error: String(d.error || ""),
            tasks: filtered
          }
        } catch (e) {
          root.todoistState = ({ ok: false, error: "parse", tasks: [] })
        }
        root.todoistBusy = false
      }
    }
    onRunningChanged: {
      if (running) return
      root.todoistBusy = false
      if (root.todoistRefreshPending) {
        root.todoistRefreshPending = false
        root.refreshTodoist()
      }
    }
  }

  Process {
    id: todoistActionProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var ok = true
        try {
          var d = JSON.parse(String(text || "{}"))
          ok = !!d.ok
          root.todoistActionFailed = !ok
          root.todoistActionMsg = ok ? "" : String(d.error || "error")
        } catch (e) {
          ok = false
          root.todoistActionFailed = true
          root.todoistActionMsg = "error"
        }
        var actionId = root.todoistActionTaskId
        root.todoistActionTaskId = ""
        if (actionId !== "" && !ok) root.todoistClearPendingClose(actionId)
        root.todoistMutating = false
        root.refreshTodoist()
        todoistFeedbackTimer.restart()
      }
    }
    onRunningChanged: if (!running) root.todoistMutating = false
  }

  Timer {
    id: todoistFeedbackTimer
    interval: 3500
    repeat: false
    onTriggered: { root.todoistActionMsg = ""; root.todoistActionFailed = false }
  }

  Process {
    id: updatesProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.updatesState = {
            ok: !!d.ok,
            repo: Array.isArray(d.repo) ? d.repo : [],
            aur: Array.isArray(d.aur) ? d.aur : [],
            total: Number(d.total || 0)
          }
        } catch (e) {
          root.updatesState = ({ ok: false, repo: [], aur: [], total: 0 })
        }
        root.updatesBusy = false
        root.updatesUpdatedAt = Date.now()
      }
    }
    onRunningChanged: if (!running) root.updatesBusy = false
  }

  Process {
    id: dockerProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.dockerState = {
            ok: !!d.ok,
            error: String(d.error || ""),
            containers: Array.isArray(d.containers) ? d.containers : []
          }
        } catch (e) {
          root.dockerState = ({ ok: false, error: "parse", containers: [] })
        }
        root.dockerBusy = false
      }
    }
    onRunningChanged: if (!running) root.dockerBusy = false
  }

  Process {
    id: dockerActionProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        root.refreshDocker()
        dockerSettleTimer.restart()
      }
    }
  }

  Timer {
    id: dockerSettleTimer
    interval: 700
    repeat: false
    onTriggered: root.refreshDocker()
  }

  Process {
    id: haProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.haState = {
            ok: !!d.ok,
            error: String(d.error || ""),
            entities: Array.isArray(d.entities) ? d.entities : []
          }
        } catch (e) {
          root.haState = ({ ok: false, error: "parse", entities: [] })
        }
        root.haBusy = false
      }
    }
    onRunningChanged: if (!running) root.haBusy = false
  }

  Process {
    id: haActionProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        root.refreshHomeAssistant()
        haSettleTimer.restart()
      }
    }
  }

  Timer {
    id: haSettleTimer
    interval: 650
    repeat: false
    onTriggered: root.refreshHomeAssistant()
  }

  Process {
    id: tailscaleProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(String(text || "{}"))
          root.tailscaleState = {
            ok: !!d.ok,
            error: String(d.error || ""),
            state: String(d.state || ""),
            running: !!d.running,
            hostname: String(d.hostname || ""),
            ips: Array.isArray(d.ips) ? d.ips : [],
            peers: Array.isArray(d.peers) ? d.peers : []
          }
        } catch (e) {
          root.tailscaleState = ({ ok: false, error: "parse", state: "", running: false, hostname: "", ips: [], peers: [] })
        }
        root.tailscaleBusy = false
      }
    }
    onRunningChanged: if (!running) root.tailscaleBusy = false
  }

  Process {
    id: tailscaleActionProc
    stdout: StdioCollector { waitForEnd: true }
    onRunningChanged: {
      if (!running) {
        root.refreshTailscale()
        tailscaleSettleTimer.restart()
      }
    }
  }

  Timer {
    id: tailscaleSettleTimer
    interval: 900
    repeat: false
    onTriggered: root.refreshTailscale()
  }

  Process {
    id: taildropProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var msg = root.tr("tailscale.sendError")
        var ok = false
        try {
          var d = JSON.parse(String(text || "{}"))
          ok = !!d.ok
          if (ok) msg = root.tr("tailscale.sent")
          else if (d.error) msg = String(d.error)
        } catch (e) {}
        root.taildropBusy = false
        Quickshell.execDetached(["omarchy-notification-send", "Taildrop", msg])
      }
    }
    onRunningChanged: if (!running) root.taildropBusy = false
  }

  Process {
    id: clipboardWatchProc
    command: ["/usr/bin/python3", "-u", root.clipboardScript, "watch"]
    running: true
    stdout: SplitParser {
      onRead: function(line) {
        try {
          var arr = JSON.parse(String(line || "[]"))
          if (Array.isArray(arr)) root.clipboardHistory = arr
        } catch (e) {}
      }
    }
    onRunningChanged: if (!running) clipboardRestartTimer.restart()
  }

  Timer {
    id: clipboardRestartTimer
    interval: 3000
    repeat: false
    onTriggered: if (!clipboardWatchProc.running) clipboardWatchProc.running = true
  }

  Process {
    id: headsetProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var actionBusy = headsetActionProc.running || !!root.pendingHeadsetCommand
        if (!actionBusy) {
          try {
            var d = JSON.parse(String(text || "{}"))
            if (d && typeof d === "object") root.headsetState = d
          } catch (e) {}
        }
        root.headsetBusy = false
        root.headsetUpdatedAt = Date.now()
      }
    }
    onRunningChanged: if (!running) root.headsetBusy = false
  }

  Process {
    id: headsetActionProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var ok = false
        var msg = ""
        try {
          var d = JSON.parse(String(text || "{}"))
          ok = !!d.ok
          msg = ok ? root.tr("devices.applied") : String(d.error || "error")
        } catch (e) {
          msg = "error"
        }
        root.lastHeadsetActionOk = ok
        root.headsetActionError = !ok
        root.headsetActionMessage = msg
        if (ok) root.headsetUpdatedAt = Date.now()
        headsetFeedbackTimer.restart()
      }
    }
    onRunningChanged: {
      if (running) return
      root.headsetBusy = false
      if (root.lastHeadsetActionOk && root.pendingHeadsetCommand) {
        var next = root.pendingHeadsetCommand
        root.pendingHeadsetCommand = null
        root.startHeadsetAction(next)
      } else if (!root.lastHeadsetActionOk) {
        root.pendingHeadsetCommand = null
        root.refreshHeadsetState(true)
      }
    }
  }

  Timer {
    id: headsetFeedbackTimer
    interval: 4500
    repeat: false
    onTriggered: { root.headsetActionMessage = ""; root.headsetActionError = false }
  }

  Process {
    id: wave3SyncProc
    command: ["/usr/bin/python3", "-u", root.wave3SyncScript]
    running: true
    stdout: SplitParser {
      onRead: function(line) {
        try {
          var d = JSON.parse(String(line || "{}"))
          if (d && typeof d === "object") root.wave3SyncState = d
        } catch (e) {}
      }
    }
    onRunningChanged: if (!running) wave3SyncRestartTimer.restart()
  }

  Timer {
    id: wave3SyncRestartTimer
    interval: 4000
    repeat: false
    onTriggered: if (!wave3SyncProc.running) wave3SyncProc.running = true
  }

  Timer {
    id: pomodoroTimer
    interval: 250
    running: root.timerRunning
    repeat: true
    onTriggered: root.timerTick()
  }

  Timer {
    id: clockTickTimer
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.clockNowMs = Date.now()
  }

  Timer {
    id: batteryTickTimer
    interval: 5000
    running: root.opened
    repeat: true
    onTriggered: {
      root.batteryTick += 1
      if (root.batteryPresent) root.refreshPower()
    }
  }

  Timer {
    id: weatherRefreshTimer
    interval: 600000
    running: root.opened
    repeat: true
    onTriggered: root.refreshWeather(false)
  }

  Timer {
    id: calendarRefreshTimer
    interval: 300000
    running: root.opened
    repeat: true
    onTriggered: root.refreshCalendar(false)
  }

  Timer {
    id: extrasRefreshTimer
    interval: 10000
    running: root.opened
    repeat: true
    onTriggered: {
      if (root.isSectionEnabled("docker")) root.refreshDocker()
      if (root.isSectionEnabled("tailscale")) root.refreshTailscale()
      if (root.isSectionEnabled("homeassistant")) root.refreshHomeAssistant()
      if (root.currentPage === "devices") root.refreshHeadsetState(false)
    }
  }

  Timer {
    id: todoistRefreshTimer
    interval: 20000
    running: root.opened
    repeat: true
    onTriggered: if (root.isSectionEnabled("todoist")) root.refreshTodoist()
  }

  Timer {
    id: updatesPeriodicTimer
    interval: 1800000
    running: true
    repeat: true
    onTriggered: root.refreshUpdates(false)
  }

  // --- IPC Handler ---
  IpcHandler {
    target: "trikoo.control-center"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function openPage(page: string) {
      root.open()
      root.currentPage = page || "main"
    }
    function openWifiDetail(ssid: string) {
      root.open()
      root.openWifiDetail(ssid)
    }
  }

  implicitWidth: barButton.implicitWidth
  implicitHeight: barButton.implicitHeight

  // --- Top Bar Button ---
  BarIconButton {
    id: barButton
    anchors.fill: parent
    bar: root.bar
    tooltipText: ""

    iconComponent: Component {
      Shape {
        id: switchGlyph
        width: 16
        height: 12
        antialiasing: true
        layer.enabled: true
        layer.samples: 4

        ShapePath {
          fillColor: barButton.foreground
          strokeWidth: 0
          fillRule: ShapePath.OddEvenFill
          PathSvg {
            path: "M0 0h16v12H0V0ZM1 1v4h9V1H1Zm5 6v4h9V7H6Z"
          }
        }
      }
    }

    onPressed: function(b) {
      if (b === Qt.RightButton) {
        root.open()
        root.navigateTo("customize")
      } else if (b === Qt.MiddleButton) {
        root.toggleOutputMute()
      } else {
        root.toggle()
      }
    }
  }

  // Activity badge on the bar icon: timer running or updates pending.
  Rectangle {
    visible: root.timerRunning || root.updatesTotal > 0
    anchors.top: barButton.top
    anchors.right: barButton.right
    anchors.topMargin: 1
    anchors.rightMargin: 1
    width: Style.space(7)
    height: width
    radius: width / 2
    color: root.timerRunning ? themeTokens.accent : (root.bar ? root.bar.urgent : themeTokens.urgent)
    border.width: 1
    border.color: root.bar ? root.bar.background : themeTokens.bg
  }

  // =========================================================================
  // MAIN FLOATING CONTROL CENTER PANEL
  // =========================================================================
  KeyboardPanel {
    id: panel
    anchorItem: barButton
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    padding: Style.space(14)
    contentWidth: panel.fittedContentWidth(Style.space(384))
    contentHeight: panel.fittedContentHeight(activePageContainer.implicitHeight)

    // Subtract the bar strip from the overlay input mask so clicks on sibling
    // bar widgets (Wi-Fi, Power, Clock, etc.) reach the real bar directly in
    // one click instead of being swallowed by PluginBarApi's scoped clickTargets.
    mask: Region {
      x: panel.barPos === "left" ? panel.barThickness : 0
      y: panel.barPos === "top" ? panel.barThickness : 0
      width: (panel.barPos === "left" || panel.barPos === "right")
        ? Math.max(0, panel.screenW - panel.barThickness)
        : panel.screenW
      height: (panel.barPos === "top" || panel.barPos === "bottom")
        ? Math.max(0, panel.screenH - panel.barThickness)
        : panel.screenH
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: {
        if (root.currentPage !== "main") root.navigateBack()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Back || ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_Left)) {
          if (root.navigateBack()) event.accepted = true
          return
        }
        if (event.key === Qt.Key_Forward || ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_Right)) {
          if (root.navigateForward()) event.accepted = true
          return
        }
        if (root.keyboardShortcutsEnabled && root.currentPage === "main" && event.modifiers === Qt.NoModifier && !root.widgetTextInputFocused) {
          var t = String(event.text || "").toLowerCase()
          if (t === "w") { root.navigateTo("wifi"); event.accepted = true }
          else if (t === "b") { root.navigateTo("bluetooth"); event.accepted = true }
          else if (t === "s") { root.navigateTo("system"); event.accepted = true }
          else if (t === "d") { root.navigateTo("display"); event.accepted = true }
          else if (t === "a") { root.navigateTo("audio"); event.accepted = true }
          else if (t === "n") { root.toggleNightlight(); event.accepted = true }
          else if (t === "m") { root.toggleOutputMute(); event.accepted = true }
          else if (t === ",") { root.navigateTo("customize"); event.accepted = true }
        }
      }

      // Mouse side buttons (Back / Forward) work anywhere in the panel like Chrome.
      // Placed at z: -1 (behind activePageContainer) so Back/Forward bubble here
      // cleanly without ever sitting above child cursor/hover areas.
      MouseArea {
        id: sideNavMouse
        anchors.fill: parent
        anchors.margins: -panel.padding
        z: -1
        enabled: true
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        hoverEnabled: false
        onPressed: function(mouse) {
          if (mouse.button === Qt.BackButton) {
            root.navigateBack()
            mouse.accepted = true
          } else if (mouse.button === Qt.ForwardButton) {
            root.navigateForward()
            mouse.accepted = true
          }
        }
      }

      Item {
        id: activePageContainer
        width: parent.width
        readonly property real mainMaxHeight: {
          var avail = panel.availableCardHeight > 0 ? panel.availableCardHeight : Style.space(780)
          return Math.max(Style.space(160), avail - panel.verticalContentInset)
        }
        implicitHeight: root.currentPage === "main"
          ? Math.min(mainColumn.implicitHeight, mainMaxHeight)
          : subPageColumn.implicitHeight
        height: implicitHeight
        clip: true

        property Item _slideTarget: null
        property real _slideFromX: 0

        function runPageTransition(target, dir) {
          if (!target) return
          pageSlideAnim.stop()
          mainFlickable.x = 0
          mainFlickable.opacity = 1
          subPageColumn.x = 0
          subPageColumn.opacity = 1
          subPageBody.x = 0
          subPageBody.opacity = 1
          var dur = Style.duration(180)
          if (dur <= 0) return
          _slideTarget = target
          _slideFromX = (dir >= 0 ? 1 : -1) * Style.space(18)
          target.x = _slideFromX
          target.opacity = 0
          pageSlideAnim.restart()
        }

        ParallelAnimation {
          id: pageSlideAnim
          NumberAnimation {
            target: activePageContainer._slideTarget
            property: "x"
            from: activePageContainer._slideFromX
            to: 0
            duration: Style.duration(180)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
          NumberAnimation {
            target: activePageContainer._slideTarget
            property: "opacity"
            from: 0
            to: 1
            duration: Style.duration(150)
            easing.type: Easing.OutCubic
          }
        }

        // =====================================================================
        // MAIN BENTO GRID VIEW (Dynamic macOS-style customizable order & visibility)
        // =====================================================================
        Flickable {
          id: mainFlickable
          visible: root.currentPage === "main"
          width: parent.width
          height: activePageContainer.implicitHeight
          contentWidth: width
          contentHeight: mainColumn.implicitHeight
          interactive: contentHeight > height
          boundsBehavior: Flickable.StopAtBounds
          clip: true
          ScrollBar.vertical: ScrollBar {
            policy: mainFlickable.contentHeight > mainFlickable.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
          }
          TouchpadScroll { flickable: mainFlickable }

          Item {
            id: mainColumn
            visible: root.currentPage === "main"
            width: mainFlickable.width
            readonly property int spacing: Style.space(10)
          // Only animate section y-shifts while actively viewing main (e.g. media
          // appearing/disappearing); never while opening or navigating back.
          readonly property bool layoutAnimReady: root.opened && root.currentPage === "main" && !pageSlideAnim.running

          function sectionItem(key) {
            if (key === "bento") return topBentoRow
            if (key === "system") return systemBentoCard
            if (key === "display") return displayBentoCard
            if (key === "sound") return soundBentoCard
            if (key === "media") return mediaBentoCard
            if (key === "weather") return weatherCard
            if (key === "calendar") return calendarCard
            if (key === "focus") return focusCard
            if (key === "miniwidgets") return miniWidgetsCard
            if (key === "devices") return devicesCard
            if (key === "battery") return batteryCard
            if (key === "timer") return timerCard
            if (key === "obsidian") return obsidianCard
            if (key === "todoist") return todoistCard
            if (key === "updates") return updatesCard
            if (key === "docker") return dockerCard
            if (key === "homeassistant") return haCard
            if (key === "tailscale") return tailscaleCard
            if (key === "clipboard") return clipboardCard
            if (key === "actions") return footerActionsRow
            return null
          }

          // Pure data visibility check (independent of mainColumn/panel .visible)
          // so cards keep their true y positions while closed or on a sub-page.
          function sectionShown(key) {
            if (!root.isSectionEnabled(key)) return false
            if (key === "bento") {
              return root.tileVisible("wifi") || root.tileVisible("bluetooth")
                  || root.tileVisible("dnd") || root.tileVisible("nightlight") || root.tileVisible("stayawake")
            }
            if (key === "media") {
              return root.hasMedia
            }
            if (key === "actions") {
              return root.visibleQuickActions.length > 0
            }
            if (key === "battery") {
              return root.batteryPresent
            }
            return true
          }

          function sectionHeight(key) {
            var it = sectionItem(key)
            if (!it) return 0
            if (it.implicitHeight > 0) return it.implicitHeight
            return it.height > 0 ? it.height : 0
          }

          function sectionY(key) {
            var order = root.layoutOrder
            var pos = 0
            for (var i = 0; i < order.length; i++) {
              var k = order[i]
              if (k === key) return pos
              if (sectionShown(k)) pos += sectionHeight(k) + spacing
            }
            return pos
          }

          readonly property real sectionsTotalHeight: {
            var order = root.layoutOrder
            var h = 0
            var shown = 0
            for (var i = 0; i < order.length; i++) {
              var k = order[i]
              if (sectionShown(k)) {
                if (shown > 0) h += spacing
                h += sectionHeight(k)
                shown++
              }
            }
            return h
          }

          implicitHeight: sectionsTotalHeight + (sectionsTotalHeight > 0 ? Style.space(6) : 0) + editControlsStrip.implicitHeight

          // --- ROW 1: Connectivity Left | Focus + NightLight/StayAwake Right ---
          Row {
            id: topBentoRow
            readonly property bool hasConn: root.tileVisible("wifi") || root.tileVisible("bluetooth") || root.tileVisible("localsend")
            readonly property bool hasFocus: root.tileVisible("dnd") || root.tileVisible("nightlight") || root.tileVisible("stayawake")
            visible: root.isSectionEnabled("bento") && (hasConn || hasFocus)
            y: mainColumn.sectionY("bento")
            width: parent.width
            height: bentoHeight
            spacing: Style.space(10)
            readonly property real colWidth: (hasConn && hasFocus) ? Math.floor((width - spacing) / 2) : width
            readonly property int bentoHeight: Style.space(184)
            Behavior on y { enabled: mainColumn.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            BentoCard {
              visible: topBentoRow.hasConn
              theme: themeTokens
              width: topBentoRow.colWidth
              height: topBentoRow.bentoHeight
              padding: Style.space(10)

              Column {
                anchors.fill: parent
                spacing: Style.space(6)
                readonly property int visCount: (root.tileVisible("wifi") ? 1 : 0) + (root.tileVisible("bluetooth") ? 1 : 0) + (root.tileVisible("localsend") ? 1 : 0)
                readonly property real rowH: Math.floor((height - spacing * Math.max(0, visCount - 1)) / Math.max(1, visCount))

                ConnectivityRow {
                  visible: root.tileVisible("wifi")
                  theme: themeTokens
                  width: parent.width
                  height: parent.rowH
                  iconText: root.wifiCardGlyph
                  title: root.wifiCardTitle
                  subtitle: root.wifiSubtitle
                  active: root.wifiEnabled || root.isEthernetActive || root.vpnActive
                  onIconClicked: root.toggleWifi()
                  onRowClicked: root.navigateTo("wifi")
                }

                ConnectivityRow {
                  visible: root.tileVisible("bluetooth")
                  theme: themeTokens
                  width: parent.width
                  height: parent.rowH
                  iconText: !root.btEnabled ? "󰂲" : (root.btConnected.length > 0 ? "󰂱" : "󰂯")
                  title: "Bluetooth"
                  subtitle: root.btSubtitle
                  active: root.btEnabled
                  onIconClicked: root.toggleBluetooth()
                  onRowClicked: root.navigateTo("bluetooth")
                }

                ConnectivityRow {
                  visible: root.tileVisible("localsend")
                  theme: themeTokens
                  width: parent.width
                  height: parent.rowH
                  iconSource: Qt.resolvedUrl("localsend-symbolic.svg")
                  title: root.tr("ls.title")
                  subtitle: root.lsSubtitle
                  active: root.lsRunning
                  onIconClicked: root.toggleLocalSend()
                  onRowClicked: root.navigateTo("localsend")
                }
              }
            }

            Column {
              visible: topBentoRow.hasFocus
              width: topBentoRow.colWidth
              height: topBentoRow.bentoHeight
              spacing: Style.space(10)
              readonly property bool hasDnd: root.tileVisible("dnd")
              readonly property bool hasBottomModes: root.tileVisible("nightlight") || root.tileVisible("stayawake")
              readonly property int halfHeight: Math.floor((height - spacing) / 2)

              BentoCard {
                visible: parent.hasDnd
                theme: themeTokens
                width: parent.width
                height: parent.hasBottomModes ? parent.halfHeight : parent.height
                active: root.dndEnabled
                clickable: true
                onClicked: root.toggleDnd()

                Row {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(12)
                  anchors.rightMargin: Style.space(12)
                  spacing: Style.space(10)

                  IconBadge {
                    theme: themeTokens
                    anchors.verticalCenter: parent.verticalCenter
                    size: Style.space(34)
                    iconText: root.dndEnabled ? "󰂛" : "󰂚"
                    active: root.dndEnabled
                    interactive: false
                  }

                  Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Style.space(44)
                    spacing: Style.space(1)

                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: root.tr("dnd.title")
                      color: themeTokens.fg
                      font.family: themeTokens.uiFontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.weight: Font.DemiBold
                      elide: Text.ElideRight
                    }

                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: root.dndEnabled ? root.tr("dnd.enabled") : root.tr("common.off")
                      color: root.dndEnabled ? themeTokens.accent : themeTokens.dimFg
                      font.family: themeTokens.uiFontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                    }
                  }
                }
              }

              Row {
                visible: parent.hasBottomModes
                width: parent.width
                height: parent.hasDnd ? parent.halfHeight : parent.height
                spacing: Style.space(10)
                readonly property bool bothModes: root.tileVisible("nightlight") && root.tileVisible("stayawake")
                readonly property real miniWidth: bothModes ? Math.floor((width - spacing) / 2) : width

                BentoCard {
                  visible: root.tileVisible("nightlight")
                  theme: themeTokens
                  width: parent.miniWidth
                  height: parent.height
                  active: root.nightlightEnabled
                  clickable: true
                  onClicked: root.toggleNightlight()

                  Column {
                    anchors.centerIn: parent
                    width: parent.width - Style.space(10)
                    spacing: Style.space(6)

                    IconBadge {
                      theme: themeTokens
                      anchors.horizontalCenter: parent.horizontalCenter
                      size: Style.space(30)
                      iconText: "󰔎"
                      active: root.nightlightEnabled
                      interactive: false
                    }

                    Text {
                      width: parent.width
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      text: root.tr("nightlight.title")
                      color: themeTokens.fg
                      font.family: themeTokens.uiFontFamily
                      font.pixelSize: Style.font.caption
                      font.weight: Font.Medium
                      elide: Text.ElideRight
                    }
                  }
                }

                BentoCard {
                  visible: root.tileVisible("stayawake")
                  theme: themeTokens
                  width: parent.miniWidth
                  height: parent.height
                  active: root.stayAwake
                  clickable: true
                  onClicked: root.toggleStayAwake()

                  Column {
                    anchors.centerIn: parent
                    width: parent.width - Style.space(10)
                    spacing: Style.space(6)

                    IconBadge {
                      theme: themeTokens
                      anchors.horizontalCenter: parent.horizontalCenter
                      size: Style.space(30)
                      iconText: "󰅶"
                      active: root.stayAwake
                      interactive: false
                    }

                    Text {
                      width: parent.width
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      text: root.tr("stayAwake.title")
                      color: themeTokens.fg
                      font.family: themeTokens.uiFontFamily
                      font.pixelSize: Style.font.caption
                      font.weight: Font.Medium
                      elide: Text.ElideRight
                    }
                  }
                }
              }
            }
          }

          // --- ROW 2: Live Dual-Trace Oscilloscope & Hardware Telemetry Card ---
          BentoCard {
            id: systemBentoCard
            visible: root.isSectionEnabled("system")
            y: mainColumn.sectionY("system")
            theme: themeTokens
            width: parent.width
            implicitHeight: sysCardCol.implicitHeight + Style.space(16)
            padding: Style.space(8)
            Behavior on y { enabled: mainColumn.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Column {
              id: sysCardCol
              width: parent.width
              spacing: Style.space(6)
              readonly property var cpuObj: root.sysMetrics && root.sysMetrics.cpu ? root.sysMetrics.cpu : ({ percent: 0, temp: -1, freqGhz: 0 })
              readonly property var gpuObj: root.sysMetrics && root.sysMetrics.gpu ? root.sysMetrics.gpu : ({ available: false, percent: 0, temp: -1, powerW: 0 })
              readonly property var ramObj: root.sysMetrics && root.sysMetrics.ram ? root.sysMetrics.ram : ({ usedGb: 0, totalGb: 0, percent: 0, cachedPercent: 0 })
              readonly property var diskObj: root.sysMetrics && root.sysMetrics.disk ? root.sysMetrics.disk : ({ percent: 0, availGb: 0, totalGb: 0, latencyMs: 0 })
              readonly property bool cpuHot: Number(cpuObj.percent || 0) >= 85 || Number(cpuObj.temp || 0) >= 80
              readonly property bool gpuHot: Number(gpuObj.percent || 0) >= 90 || Number(gpuObj.temp || 0) >= 82
              readonly property bool ramHot: Number(ramObj.percent || 0) >= 88
              readonly property bool diskHot: Number(diskObj.percent || 0) >= 90 || Number(diskObj.latencyMs || 0) >= 20

              CardHeader {
                theme: themeTokens
                title: root.tr("sys.header")
                summary: root.sysCardSummary
                onClicked: root.navigateTo("system")
              }

              TelemetryGraph {
                theme: themeTokens
                width: parent.width - Style.space(4)
                anchors.horizontalCenter: parent.horizontalCenter
                height: Style.space(66)
                primaryHistory: root.sysCpuHistory
                secondaryHistory: root.sysGpuHistory
                secondaryVisible: !!sysCardCol.gpuObj.available
                historyVersion: root.sysHistoryVersion
                primaryLabel: "CPU"
                secondaryLabel: "GPU"
                primaryColor: sysCardCol.cpuHot ? themeTokens.urgent : themeTokens.accent
                secondaryColor: sysCardCol.gpuHot ? themeTokens.urgent : themeTokens.secondaryAccent
                sampleIntervalSec: 1.0
              }

              Row {
                width: parent.width - Style.space(4)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.space(6)
                readonly property int cols: 3
                readonly property real tileW: Math.floor((width - spacing * (cols - 1)) / cols)

                // CPU micro-tile
                Rectangle {
                  width: parent.tileW
                  height: Style.space(34)
                  radius: Math.min(themeTokens.radius, Style.space(4))
                  color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.04)
                  border.width: 1
                  border.color: themeTokens.cardBorder

                  Column {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(7)
                    anchors.rightMargin: Style.space(7)
                    anchors.topMargin: Style.space(4)
                    anchors.bottomMargin: Style.space(5)
                    spacing: Style.space(2)

                    RowLayout {
                      width: parent.width
                      spacing: Style.space(3)
                      Text {
                        textFormat: Text.PlainText
                        text: "CPU"
                        color: themeTokens.dimFg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.Bold
                        Layout.fillWidth: true
                      }
                      Text {
                        textFormat: Text.PlainText
                        text: Number(sysCardCol.cpuObj.temp || 0) > 0
                          ? (Math.round(Number(sysCardCol.cpuObj.temp)) + "°C")
                          : (Number(sysCardCol.cpuObj.freqGhz || 0) > 0
                              ? (Number(sysCardCol.cpuObj.freqGhz).toFixed(2) + " GHz")
                              : (Math.round(Number(sysCardCol.cpuObj.percent || 0)) + "%"))
                        color: sysCardCol.cpuHot ? themeTokens.urgent : themeTokens.fg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.DemiBold
                      }
                    }

                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: Number(sysCardCol.cpuObj.temp || 0) > 0 && Number(sysCardCol.cpuObj.freqGhz || 0) > 0
                        ? (Number(sysCardCol.cpuObj.freqGhz).toFixed(2) + " GHz")
                        : (Number(sysCardCol.cpuObj.load1 || 0) > 0
                            ? ("Load " + Number(sysCardCol.cpuObj.load1).toFixed(2))
                            : (Math.round(Number(sysCardCol.cpuObj.percent || 0)) + "% load"))
                      color: themeTokens.subtleFg
                      font.family: themeTokens.fontFamily
                      font.pixelSize: Style.font.caption - 2
                      elide: Text.ElideRight
                    }
                  }
                }

                // GPU micro-tile
                Rectangle {
                  visible: !!sysCardCol.gpuObj.available
                  width: parent.tileW
                  height: Style.space(34)
                  radius: Math.min(themeTokens.radius, Style.space(4))
                  color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.04)
                  border.width: 1
                  border.color: themeTokens.cardBorder

                  Column {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(7)
                    anchors.rightMargin: Style.space(7)
                    anchors.topMargin: Style.space(4)
                    anchors.bottomMargin: Style.space(5)
                    spacing: Style.space(2)

                    RowLayout {
                      width: parent.width
                      spacing: Style.space(3)
                      Text {
                        textFormat: Text.PlainText
                        text: "GPU"
                        color: themeTokens.dimFg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.Bold
                        Layout.fillWidth: true
                      }
                      Text {
                        textFormat: Text.PlainText
                        text: Number(sysCardCol.gpuObj.temp || 0) > 0 ? (Math.round(Number(sysCardCol.gpuObj.temp)) + "°C") : "—"
                        color: sysCardCol.gpuHot ? themeTokens.urgent : themeTokens.fg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.DemiBold
                      }
                    }

                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: Number(sysCardCol.gpuObj.vramTotalGb || 0) > 0
                        ? (Number(sysCardCol.gpuObj.vramUsedGb || 0).toFixed(1) + "/" + Math.round(Number(sysCardCol.gpuObj.vramTotalGb)) + "G")
                        : (Math.round(Number(sysCardCol.gpuObj.percent || 0)) + "%")
                      color: themeTokens.subtleFg
                      font.family: themeTokens.fontFamily
                      font.pixelSize: Style.font.caption - 2
                      elide: Text.ElideRight
                    }
                  }
                }

                // RAM micro-tile with Active + Cached stacked bar
                Rectangle {
                  width: parent.tileW
                  height: Style.space(34)
                  radius: Math.min(themeTokens.radius, Style.space(4))
                  color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.04)
                  border.width: 1
                  border.color: themeTokens.cardBorder

                  Column {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(7)
                    anchors.rightMargin: Style.space(7)
                    anchors.topMargin: Style.space(4)
                    anchors.bottomMargin: Style.space(5)
                    spacing: Style.space(4)

                    RowLayout {
                      width: parent.width
                      spacing: Style.space(3)
                      Text {
                        textFormat: Text.PlainText
                        text: "RAM"
                        color: themeTokens.dimFg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.Bold
                        Layout.fillWidth: true
                      }
                      Text {
                        textFormat: Text.PlainText
                        text: Number(sysCardCol.ramObj.totalGb || 0) > 0
                          ? (Number(sysCardCol.ramObj.usedGb || 0).toFixed(1) + "/" + Math.round(Number(sysCardCol.ramObj.totalGb)) + "G")
                          : "—"
                        color: sysCardCol.ramHot ? themeTokens.urgent : themeTokens.fg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.DemiBold
                      }
                    }

                    Rectangle {
                      width: parent.width
                      height: Style.space(4)
                      radius: Math.min(themeTokens.radius, 2)
                      color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.12)
                      clip: true

                      Rectangle {
                        id: ramMiniActive
                        height: parent.height
                        width: Math.max(0, Math.min(parent.width, parent.width * (Number(sysCardCol.ramObj.percent || 0) / 100.0)))
                        color: sysCardCol.ramHot ? themeTokens.urgent : themeTokens.accent
                        Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
                      }

                      Rectangle {
                        anchors.left: ramMiniActive.right
                        anchors.leftMargin: ramMiniActive.width > 0 ? 1 : 0
                        height: parent.height
                        width: Math.max(0, Math.min(parent.width - ramMiniActive.width - 1, parent.width * (Number(sysCardCol.ramObj.cachedPercent || 0) / 100.0)))
                        color: Qt.rgba(themeTokens.secondaryAccent.r, themeTokens.secondaryAccent.g, themeTokens.secondaryAccent.b, 0.5)
                        Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
                      }
                    }
                  }
                }

                // DISK micro-tile (matching RAM bar layout, shown when GPU tile is absent)
                Rectangle {
                  visible: !sysCardCol.gpuObj.available
                  width: parent.tileW
                  height: Style.space(34)
                  radius: Math.min(themeTokens.radius, Style.space(4))
                  color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.04)
                  border.width: 1
                  border.color: themeTokens.cardBorder

                  Column {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(7)
                    anchors.rightMargin: Style.space(7)
                    anchors.topMargin: Style.space(4)
                    anchors.bottomMargin: Style.space(5)
                    spacing: Style.space(4)

                    RowLayout {
                      width: parent.width
                      spacing: Style.space(3)
                      Text {
                        textFormat: Text.PlainText
                        text: "DISK"
                        color: themeTokens.dimFg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.Bold
                        Layout.fillWidth: true
                      }
                      Text {
                        textFormat: Text.PlainText
                        text: Number(sysCardCol.diskObj.totalGb || 0) > 0
                          ? (Math.round(Number(sysCardCol.diskObj.usedGb || 0)) + "/" + Math.round(Number(sysCardCol.diskObj.totalGb)) + "G")
                          : "—"
                        color: sysCardCol.diskHot ? themeTokens.urgent : themeTokens.fg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.caption - 1
                        font.weight: Font.DemiBold
                      }
                    }

                    Rectangle {
                      width: parent.width
                      height: Style.space(4)
                      radius: Math.min(themeTokens.radius, 2)
                      color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.12)
                      clip: true

                      Rectangle {
                        height: parent.height
                        width: Math.max(0, Math.min(parent.width, parent.width * (Number(sysCardCol.diskObj.percent || 0) / 100.0)))
                        color: sysCardCol.diskHot ? themeTokens.urgent : themeTokens.secondaryAccent
                        Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
                      }
                    }
                  }
                }
              }
            }
          }

          // --- ROW 3: Display Card (Full-width clickable header!) ---
          BentoCard {
            id: displayBentoCard
            visible: root.isSectionEnabled("display")
            y: mainColumn.sectionY("display")
            theme: themeTokens
            width: parent.width
            implicitHeight: displayCardCol.implicitHeight + padding * 2
            padding: Style.space(3)
            Behavior on y { enabled: mainColumn.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Column {
              id: displayCardCol
              width: parent.width
              spacing: Style.space(1)

              CardHeader {
                theme: themeTokens
                height: Style.space(16)
                title: root.tr("display.header")
                summary: root.displayCardSummary
                onClicked: root.navigateTo("display")
              }

              Row {
                width: parent.width - Style.space(4)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.space(10)

                IconBadge {
                  id: sunBadge
                  theme: themeTokens
                  anchors.verticalCenter: parent.verticalCenter
                  size: Style.space(16)
                  iconText: "󰃟"
                  active: root.brightnessPercent >= 50
                  onClicked: root.setBrightness(root.brightnessPercent >= 75 ? 35 : 100)
                }

                ControlSlider {
                  id: brightnessSlider
                  bar: root.bar
                  width: parent.width - sunBadge.width - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: Style.space(16)
                  minimum: 1
                  maximum: 100
                  step: 5
                  integer: true
                  value: root.brightnessPercent
                  onMoved: function(v) { root.setBrightness(v) }
                }
              }
            }
          }

          // --- ROW 4: Sound Card (Full-width clickable header!) ---
          BentoCard {
            id: soundBentoCard
            visible: root.isSectionEnabled("sound")
            y: mainColumn.sectionY("sound")
            theme: themeTokens
            width: parent.width
            implicitHeight: soundCardCol.implicitHeight + padding * 2
            padding: Style.space(3)
            Behavior on y { enabled: mainColumn.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Column {
              id: soundCardCol
              width: parent.width
              spacing: Style.space(1)

              CardHeader {
                theme: themeTokens
                height: Style.space(16)
                title: root.tr("sound.header")
                summary: root.activeSinkLabel + " · "
                  + (root.outputMuted ? root.tr("common.off") : Math.round((volumeSlider.dragging ? volumeSlider.liveValue : root.outputVolume) * 100) + "%")
                onClicked: root.navigateTo("audio")
              }

              Row {
                width: parent.width - Style.space(4)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.space(10)
                readonly property bool showMicBtn: !!root.source

                IconBadge {
                  id: volBadge
                  theme: themeTokens
                  anchors.verticalCenter: parent.verticalCenter
                  size: Style.space(16)
                  iconText: root.outputIcon(volumeSlider.dragging ? volumeSlider.liveValue : root.outputVolume)
                  active: !root.outputMuted && root.outputVolume > 0
                  onClicked: root.toggleOutputMute()
                }

                ControlSlider {
                  id: volumeSlider
                  bar: root.bar
                  width: parent.width - volBadge.width - parent.spacing - (parent.showMicBtn ? (micMuteBadge.width + parent.spacing) : 0)
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: Style.space(16)
                  minimum: 0
                  maximum: 1
                  step: 0.05
                  value: root.outputVolume
                  onMoved: function(v) { root.setOutputVolume(v) }
                  onRightClicked: root.toggleOutputMute()
                }

                IconBadge {
                  id: micMuteBadge
                  visible: parent.showMicBtn
                  theme: themeTokens
                  anchors.verticalCenter: parent.verticalCenter
                  size: Style.space(16)
                  iconText: root.inputMuted ? "󰍭" : "󰍬"
                  active: !root.inputMuted
                  urgent: root.inputMuted
                  onClicked: root.toggleInputMute()
                }
              }
            }
          }

          // --- ROW 5: Now Playing (all MPRIS players at once, each with own controls) ---
          BentoCard {
            id: mediaBentoCard
            visible: root.isSectionEnabled("media") && root.hasMedia
            y: mainColumn.sectionY("media")
            theme: themeTokens
            width: parent.width
            implicitHeight: mediaColumn.implicitHeight + padding * 2
            height: implicitHeight
            padding: Style.space(10)
            Behavior on y { enabled: mainColumn.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Column {
              id: mediaColumn
              anchors.left: parent.left
              anchors.right: parent.right
              spacing: Style.space(8)

              SegmentedPills {
                visible: root.mediaPlayerChoices.length > 1
                theme: themeTokens
                width: parent.width
                items: root.mediaPlayerChoices
                currentValue: root.selectedMediaPlayer ? root.mprisPlayerKey(root.selectedMediaPlayer) : ""
                onSelected: function(index, value, item) {
                  root.selectedMprisKey = String(value)
                }
              }

              Repeater {
                model: Mpris.players

                delegate: Item {
                  id: playerRow
                  required property var modelData
                  readonly property var player: modelData
                  readonly property bool shown: !!(player && (player.trackTitle || player.trackArtist || player.isPlaying || player.canPlay))
                  readonly property bool selected: !!(root.selectedMediaPlayer && root.mprisPlayerKey(player) === root.mprisPlayerKey(root.selectedMediaPlayer))
                  readonly property bool playing: !!(player && player.isPlaying)
                  readonly property string appName: player ? root.singleLineText(player.identity || player.desktopEntry) : ""
                  readonly property string title: {
                    var t = player ? root.singleLineText(player.trackTitle) : ""
                    return t || appName || root.tr("media.nothingPlaying")
                  }
                  readonly property string subtitle: {
                    if (!player) return root.tr("media.player")
                    var artist = root.singleLineText(player.trackArtist)
                    if (artist && appName) return artist + " · " + appName
                    return artist || appName || root.tr("media.label")
                  }
                  readonly property string artUrl: player && player.trackArtUrl ? String(player.trackArtUrl) : ""
                  readonly property real playerLength: player && player.length > 0 ? Number(player.length) : 0
                  readonly property bool seekable: !!(player && player.canSeek && playerLength > 0)
                  property real position: 0
                  readonly property real progress: playerLength > 0 ? Math.max(0, Math.min(1, position / playerLength)) : 0

                  visible: shown && selected
                  width: mediaColumn.width
                  height: (shown && selected) ? Style.space(playerLength > 0 ? 52 : 46) : 0

                  Timer {
                    interval: 1000
                    running: root.opened && playerRow.shown && playerRow.selected && playerRow.playerLength > 0 && !!(playerRow.player && playerRow.player.positionSupported)
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: {
                      if (playerRow.player && playerRow.player.positionSupported) {
                        playerRow.position = Number(playerRow.player.position || 0)
                      }
                    }
                  }

                  function seekToRatio(ratio) {
                    if (!playerRow.seekable) return
                    var clamped = Math.max(0, Math.min(1, Number(ratio) || 0))
                    var targetSec = clamped * playerRow.playerLength
                    playerRow.player.position = targetSec
                    playerRow.position = targetSec
                  }

                  Row {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: parent.height - (playerRow.playerLength > 0 ? Style.space(8) : 0)
                    spacing: Style.space(10)

                    Rectangle {
                      id: artBox
                      width: Math.min(Style.space(42), parent.height)
                      height: width
                      anchors.verticalCenter: parent.verticalCenter
                      radius: Math.min(themeTokens.radius, height / 2)
                      color: playerRow.playing ? themeTokens.cardActiveFill : themeTokens.badgeOffFill
                      border.width: 1
                      border.color: themeTokens.cardBorder
                      clip: true

                      Image {
                        id: albumArtImg
                        anchors.fill: parent
                        visible: playerRow.artUrl !== "" && status === Image.Ready
                        source: playerRow.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                      }

                      Text {
                        anchors.centerIn: parent
                        visible: !albumArtImg.visible
                        textFormat: Text.PlainText
                        text: playerRow.playing ? "󰎈" : "󰎆"
                        color: playerRow.playing ? themeTokens.accent : themeTokens.dimFg
                        font.family: themeTokens.fontFamily
                        font.pixelSize: Style.font.heading
                      }
                    }

                    Column {
                      anchors.verticalCenter: parent.verticalCenter
                      width: Math.max(0, parent.width - artBox.width - playerControlsRow.width - parent.spacing * 2)
                      spacing: Style.space(2)
                      clip: true

                      Text {
                        width: parent.width
                        text: playerRow.title
                        textFormat: Text.PlainText
                        color: themeTokens.fg
                        font.family: themeTokens.uiFontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.weight: Font.DemiBold
                        maximumLineCount: 1
                        elide: Text.ElideRight
                      }

                      Text {
                        width: parent.width
                        text: playerRow.subtitle
                        textFormat: Text.PlainText
                        color: themeTokens.dimFg
                        font.family: themeTokens.uiFontFamily
                        font.pixelSize: Style.font.caption
                        maximumLineCount: 1
                        elide: Text.ElideRight
                      }
                    }

                    Row {
                      id: playerControlsRow
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(4)

                      IconBadge {
                        theme: themeTokens
                        anchors.verticalCenter: parent.verticalCenter
                        size: Style.space(30)
                        iconText: "󰒮"
                        active: false
                        opacity: playerRow.player && playerRow.player.canGoPrevious ? 1.0 : 0.35
                        interactive: !!(playerRow.player && playerRow.player.canGoPrevious)
                        onClicked: if (playerRow.player) playerRow.player.previous()
                      }

                      IconBadge {
                        theme: themeTokens
                        anchors.verticalCenter: parent.verticalCenter
                        size: Style.space(30)
                        iconText: playerRow.playing ? "󰏤" : "󰐊"
                        active: playerRow.playing
                        opacity: playerRow.player && (playerRow.player.canTogglePlaying || playerRow.player.canPlay || playerRow.player.canPause) ? 1.0 : 0.35
                        interactive: !!(playerRow.player && (playerRow.player.canTogglePlaying || playerRow.player.canPlay || playerRow.player.canPause))
                        onClicked: if (playerRow.player) playerRow.player.togglePlaying()
                      }

                      IconBadge {
                        theme: themeTokens
                        anchors.verticalCenter: parent.verticalCenter
                        size: Style.space(30)
                        iconText: "󰒭"
                        active: false
                        opacity: playerRow.player && playerRow.player.canGoNext ? 1.0 : 0.35
                        interactive: !!(playerRow.player && playerRow.player.canGoNext)
                        onClicked: if (playerRow.player) playerRow.player.next()
                      }
                    }
                  }

                  // Live seekable progress hairline along the bottom edge of each player
                  Rectangle {
                    visible: playerRow.playerLength > 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: seekMouse.containsMouse && playerRow.seekable ? Style.space(5) : Style.space(3)
                    radius: Math.min(themeTokens.radius, height / 2)
                    color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.14)
                    clip: true

                    Behavior on height { NumberAnimation { duration: Style.duration(100) } }

                    Rectangle {
                      height: parent.height
                      width: parent.width * playerRow.progress
                      color: themeTokens.accent
                      Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                      id: seekMouse
                      anchors.fill: parent
                      anchors.topMargin: -Style.space(4)
                      anchors.bottomMargin: -Style.space(4)
                      enabled: playerRow.seekable
                      hoverEnabled: enabled
                      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: function(mouse) {
                        playerRow.seekToRatio(mouse.x / Math.max(1, width))
                      }
                    }
                  }
                }
              }
            }
          }

          // --- NEW CUSTOMIZABLE WIDGETS ---
          WeatherCard {
            id: weatherCard
            visible: root.isSectionEnabled("weather")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("weather")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          CalendarCard {
            id: calendarCard
            visible: root.isSectionEnabled("calendar")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("calendar")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          FocusCard {
            id: focusCard
            visible: root.isSectionEnabled("focus")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("focus")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          MiniWidgetsCard {
            id: miniWidgetsCard
            visible: root.isSectionEnabled("miniwidgets")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("miniwidgets")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          DevicesCard {
            id: devicesCard
            visible: root.isSectionEnabled("devices")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("devices")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          BatteryCard {
            id: batteryCard
            visible: root.isSectionEnabled("battery") && root.batteryPresent
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("battery")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          TimerCard {
            id: timerCard
            visible: root.isSectionEnabled("timer")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("timer")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          ObsidianCard {
            id: obsidianCard
            visible: root.isSectionEnabled("obsidian")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("obsidian")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          TodoistCard {
            id: todoistCard
            visible: root.isSectionEnabled("todoist")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("todoist")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          UpdatesCard {
            id: updatesCard
            visible: root.isSectionEnabled("updates")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("updates")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          DockerCard {
            id: dockerCard
            visible: root.isSectionEnabled("docker")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("docker")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          HomeAssistantCard {
            id: haCard
            visible: root.isSectionEnabled("homeassistant")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("homeassistant")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          TailscaleCard {
            id: tailscaleCard
            visible: root.isSectionEnabled("tailscale")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("tailscale")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          ClipboardCard {
            id: clipboardCard
            visible: root.isSectionEnabled("clipboard")
            root: root
            theme: themeTokens
            targetY: mainColumn.sectionY("clipboard")
            layoutAnimReady: mainColumn.layoutAnimReady
          }

          // --- ROW 6: Quick Actions Footer Strip ---
          Row {
            id: footerActionsRow
            visible: root.isSectionEnabled("actions") && root.visibleQuickActions.length > 0
            y: mainColumn.sectionY("actions")
            width: parent.width
            height: Style.space(48)
            spacing: Style.space(8)
            readonly property int actionCount: Math.max(1, root.visibleQuickActions.length)
            readonly property real actionW: Math.floor((width - spacing * (actionCount - 1)) / actionCount)
            Behavior on y { enabled: mainColumn.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Repeater {
              model: root.visibleQuickActions
              delegate: BentoCard {
                required property var modelData
                theme: themeTokens
                width: footerActionsRow.actionW
                height: Style.space(48)
                clickable: true
                onClicked: {
                  root.close()
                  Quickshell.execDetached(modelData.cmd)
                }

                Column {
                  anchors.centerIn: parent
                  width: parent.width - Style.space(8)
                  spacing: Style.space(3)

                  Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: modelData.icon
                    color: themeTokens.fg
                    font.family: themeTokens.fontFamily
                    font.pixelSize: Style.font.title
                  }

                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                    text: modelData.label
                    color: themeTokens.dimFg
                    font.family: themeTokens.uiFontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }
              }
            }
          }

          // --- Subtle macOS-style "Edit Controls" Footer Trigger ---
          Item {
            id: editControlsStrip
            y: mainColumn.sectionsTotalHeight + (mainColumn.sectionsTotalHeight > 0 ? Style.space(6) : 0)
            width: parent.width
            implicitHeight: Style.space(22)
            height: implicitHeight

            Rectangle {
              anchors.centerIn: parent
              width: editRow.implicitWidth + Style.space(16)
              height: parent.height
              radius: Math.min(themeTokens.radius, height / 2)
              color: editCtrlMouse.containsMouse ? themeTokens.cardHoverFill : "transparent"
              border.width: editCtrlMouse.containsMouse ? 1 : 0
              border.color: themeTokens.cardBorder
              Behavior on color { ColorAnimation { duration: Style.duration(110) } }

              Row {
                id: editRow
                anchors.centerIn: parent
                spacing: Style.space(5)

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: "󰒓"
                  color: editCtrlMouse.containsMouse ? themeTokens.fg : themeTokens.subtleFg
                  font.family: themeTokens.fontFamily
                  font.pixelSize: Style.font.caption
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: root.tr("custom.editControls")
                  color: editCtrlMouse.containsMouse ? themeTokens.fg : themeTokens.subtleFg
                  font.family: themeTokens.uiFontFamily
                  font.pixelSize: Style.font.caption
                  font.weight: Font.Medium
                }
              }

              MouseArea {
                id: editCtrlMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.navigateTo("customize")
              }
            }
          }
        }
        }

        // =====================================================================
        // SUB-PAGE DRILL-DOWN VIEWS
        // =====================================================================
        Column {
          id: subPageColumn
          readonly property var host: root
          visible: root.currentPage !== "main"
          width: parent.width
          spacing: Style.space(10)

          SubPageHeader {
            id: subPageHeader
            theme: themeTokens
            backLabel: root.tr("common.back")
            title: root.currentPage === "wifi" ? root.tr("net.wifiNetwork") :
                   (root.currentPage === "wifi-detail" ? (root.wifiDetailSsid || root.tr("net.wifiNetwork")) :
                   (root.currentPage === "bluetooth" ? root.tr("bt.title") :
                   (root.currentPage === "localsend" ? root.tr("ls.title") :
                   (root.currentPage === "audio" ? root.tr("sound.title") :
                   (root.currentPage === "display-hdr" ? root.tr("display.hdrTitle") :
                   (root.currentPage === "customize" ? root.tr("custom.title") :
                   (root.currentPage === "devices" ? root.tr("devices.title") :
                   (root.currentPage === "system" ? root.tr("sys.title") : root.tr("display.title")))))))))
            toggleState: root.currentPage === "wifi"
              ? ({ key: "wifi", checked: root.wifiEnabled })
              : (root.currentPage === "bluetooth"
                ? ({ key: "bluetooth", checked: root.btEnabled })
                : (root.currentPage === "localsend"
                  ? ({ key: "localsend", checked: root.lsRunning })
                  : null))
            actionText: root.currentPage === "system" ? root.tr("sys.openBtop")
              : (root.currentPage === "customize" ? (root.customizeResetArmed ? root.tr("custom.confirmReset") : root.tr("custom.reset")) : "")
            actionActive: root.currentPage === "customize" && root.customizeResetArmed
            onBackClicked: root.navigateBack()
            onToggled: {
              if (root.currentPage === "wifi") root.toggleWifi()
              else if (root.currentPage === "bluetooth") root.toggleBluetooth()
              else if (root.currentPage === "localsend") root.toggleLocalSend()
            }
            onActionClicked: {
              if (root.currentPage === "system") root.openBtop()
              else if (root.currentPage === "customize") root.handleCustomizeResetClick()
            }
          }

          PanelSeparator { id: subPageSeparator; foreground: themeTokens.fg }

          // Lazy-loaded sub-pages keep main open instant and memory lean.
          // Wrapping them in subPageBody preserves height during subpage switches
          // and lets subpage-to-subpage transitions slide smoothly below the header.
          Item {
            id: subPageBody
            width: parent.width
            property real lastMeasuredHeight: Style.space(320)
            readonly property real activeLoaderHeight: {
              if (wifiPageLoader.active && wifiPageLoader.item) return wifiPageLoader.item.implicitHeight
              if (wifiDetailPageLoader.active && wifiDetailPageLoader.item) return wifiDetailPageLoader.item.implicitHeight
              if (bluetoothPageLoader.active && bluetoothPageLoader.item) return bluetoothPageLoader.item.implicitHeight
              if (audioPageLoader.active && audioPageLoader.item) return audioPageLoader.item.implicitHeight
              if (displayPageLoader.active && displayPageLoader.item) return displayPageLoader.item.implicitHeight
              if (displayHdrPageLoader.active && displayHdrPageLoader.item) return displayHdrPageLoader.item.implicitHeight
              if (localSendPageLoader.active && localSendPageLoader.item) return localSendPageLoader.item.implicitHeight
              if (systemPageLoader.active && systemPageLoader.item) return systemPageLoader.item.implicitHeight
              if (devicesPageLoader.active && devicesPageLoader.item) return devicesPageLoader.item.implicitHeight
              if (customizePageLoader.active && customizePageLoader.item) return customizePageLoader.item.implicitHeight
              return 0
            }
            onActiveLoaderHeightChanged: {
              if (activeLoaderHeight > 0) lastMeasuredHeight = activeLoaderHeight
            }
            implicitHeight: activeLoaderHeight > 0 ? activeLoaderHeight : lastMeasuredHeight
            height: implicitHeight

            Loader {
              id: wifiPageLoader
              active: root.currentPage === "wifi"
              visible: active
              width: parent.width
              sourceComponent: Component {
                NetworkPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: wifiDetailPageLoader
              active: root.currentPage === "wifi-detail"
              visible: active
              width: parent.width
              sourceComponent: Component {
                WifiDetailPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: bluetoothPageLoader
              active: root.currentPage === "bluetooth"
              visible: active
              width: parent.width
              sourceComponent: Component {
                BluetoothPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: audioPageLoader
              active: root.currentPage === "audio"
              visible: active
              width: parent.width
              sourceComponent: Component {
                AudioPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: displayPageLoader
              active: root.currentPage === "display"
              visible: active
              width: parent.width
              sourceComponent: Component {
                DisplayPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: displayHdrPageLoader
              active: root.currentPage === "display-hdr"
              visible: active
              width: parent.width
              sourceComponent: Component {
                DisplayHdrPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: localSendPageLoader
              active: root.currentPage === "localsend"
              visible: active
              width: parent.width
              sourceComponent: Component {
                LocalSendPage {
                  root: subPageColumn.host
                  theme: themeTokens
                  transfersModel: lsTransfersModel
                }
              }
            }

            Loader {
              id: systemPageLoader
              active: root.currentPage === "system"
              visible: active
              width: parent.width
              sourceComponent: Component {
                SystemPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: devicesPageLoader
              active: root.currentPage === "devices"
              visible: active
              width: parent.width
              sourceComponent: Component {
                DevicesPage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }

            Loader {
              id: customizePageLoader
              active: root.currentPage === "customize"
              visible: active
              width: parent.width
              sourceComponent: Component {
                CustomizePage {
                  root: subPageColumn.host
                  theme: themeTokens
                }
              }
            }
          }
        }
      }
    }
  }

  // =========================================================================
  // FLOATING LIVE TRANSFER PROGRESS TOAST (zero-flicker native PanelWindow)
  // =========================================================================
  PanelWindow {
    id: lsProgressOverlay
    visible: root.lsPrimaryToast !== null
    color: "transparent"
    anchors {
      top: true
      right: true
    }
    margins {
      top: Style.space(10) + root.lsNotifOffsetPx
      right: Style.space(12)
      Behavior on top {
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
      }
    }
    implicitWidth: Style.space(380)
    implicitHeight: lsToastCard.implicitHeight
    WlrLayershell.namespace: "omarchy-localsend-progress"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Normal

    Rectangle {
      id: lsToastCard
      readonly property var tx: root.lsPrimaryToast || ({})
      readonly property string txId: String(tx.id || "")
      readonly property string txDir: String(tx.direction || "receive")
      readonly property string txPeer: String(tx.peerAlias || "Device")
      readonly property string txFile: String(tx.fileName || "")
      readonly property int txFilesTotal: Number(tx.filesTotal || 1)
      readonly property real txBytes: Number(tx.bytesTransferred || 0)
      readonly property real txTotal: Number(tx.totalBytes || 0)
      readonly property real txPct: Number(tx.percent || 0)
      readonly property string txStatus: String(tx.status || "transferring")

      width: lsProgressOverlay.implicitWidth
      implicitHeight: lsToastInner.implicitHeight + Style.space(28) + lsToastFooter.height
      radius: themeTokens.radius
      color: Commons.Color.notifications ? Commons.Color.notifications.background : themeTokens.bg
      border.width: 2
      border.color: themeTokens.accent
      clip: true

      Column {
        id: lsToastInner
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Style.space(14)
        spacing: Style.space(10)

        Row {
          width: parent.width
          spacing: Style.space(12)

          Item {
            width: Style.space(28)
            height: Style.space(28)
            anchors.verticalCenter: parent.verticalCenter

            Image {
              id: toastLogoImg
              anchors.fill: parent
              source: Qt.resolvedUrl("localsend-symbolic.svg")
              sourceSize: Qt.size(56, 56)
              smooth: true
              visible: false
              layer.enabled: true
            }

            Rectangle {
              anchors.fill: parent
              color: themeTokens.fg
              layer.enabled: true
              layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: toastLogoImg
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
              }
            }
          }

          Column {
            width: parent.width - Style.space(40)
            spacing: Style.space(7)

            Item {
              width: parent.width
              height: Style.space(20)

              Text {
                anchors.left: parent.left
                anchors.right: toastRightMeta.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.tr(lsToastCard.txDir === "send" ? "ls.sending" : "ls.receiving", lsToastCard.txPeer)
                color: themeTokens.fg
                font.family: themeTokens.uiFontFamily
                font.pixelSize: Style.font.body
                font.weight: Font.DemiBold
                elide: Text.ElideRight
              }

              Row {
                id: toastRightMeta
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(10)

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: lsToastCard.txStatus === "waiting" ? "…" : (Math.round(lsToastCard.txPct) + "%")
                  color: themeTokens.accent
                  font.family: themeTokens.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.weight: Font.Bold
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: "×"
                  color: toastCloseMouse.containsMouse ? themeTokens.fg : themeTokens.dimFg
                  font.family: themeTokens.uiFontFamily
                  font.pixelSize: Style.font.heading

                  MouseArea {
                    id: toastCloseMouse
                    anchors.fill: parent
                    anchors.margins: -Style.space(4)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.hideLsToast(lsToastCard.txId)
                  }
                }
              }
            }

            Rectangle {
              width: parent.width
              height: Style.space(6)
              radius: Math.min(themeTokens.radius, height / 2)
              color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.15)
              clip: true

              Rectangle {
                height: parent.height
                width: lsToastCard.txStatus === "waiting"
                  ? parent.width * 0.25
                  : Math.max(height, parent.width * Math.max(0, Math.min(1, lsToastCard.txPct / 100.0)))
                radius: Math.min(themeTokens.radius, height / 2)
                color: themeTokens.accent

                Behavior on width {
                  NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
                }
              }
            }

            Item {
              width: parent.width
              height: Style.space(16)

              Text {
                anchors.left: parent.left
                anchors.right: toastBytesLbl.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: lsToastCard.txFilesTotal > 1 ? (lsToastCard.txFilesTotal + " files") : lsToastCard.txFile
                color: themeTokens.dimFg
                font.family: themeTokens.uiFontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideMiddle
              }

              Text {
                id: toastBytesLbl
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: lsToastCard.txStatus === "waiting"
                  ? root.tr("ls.waiting")
                  : (root.lsFormatBytes(lsToastCard.txBytes) + " / " + root.lsFormatBytes(lsToastCard.txTotal))
                color: themeTokens.dimFg
                font.family: themeTokens.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }

      Rectangle {
        id: lsToastFooter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        anchors.bottomMargin: 2
        height: Style.space(34)
        color: toastHideMouse.containsMouse ? themeTokens.cardHoverFill : "transparent"

        Rectangle {
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: 1
          color: Qt.rgba(themeTokens.fg.r, themeTokens.fg.g, themeTokens.fg.b, 0.14)
        }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "Hide"
          color: themeTokens.fg
          font.family: themeTokens.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        MouseArea {
          id: toastHideMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.hideLsToast(lsToastCard.txId)
        }
      }
    }
  }
}
