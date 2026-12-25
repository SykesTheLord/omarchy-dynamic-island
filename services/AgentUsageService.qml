import QtQuick
import Quickshell
import Quickshell.Io

// What every AI agent and provider has used: limits, balances, tokens by day
// and by model. Omarchy's omarchy-agent-usage-update writes one record per
// agent; its Agents bar widget runs it every 15 minutes. This does the same,
// so the widget is not needed, and leaves it alone while the records are fresh.
Item {
  id: usage
  visible: false

  property bool enabled2: true
  property string folder: ""
  property bool watching: false      // the usage view is open

  property var providers: []         // those with something to show; see shape()
  property bool loaded: false
  readonly property bool busy: updater.running
  property string note: ""           // what the last action could not do
  readonly property real weekTokens: providers.reduce((sum, p) => sum + p.week, 0)

  readonly property int every: 900000
  property double updatedAt: 0       // when the oldest record was written
  property double ranAt: 0
  property var retry: []             // agents whose limits could not be asked
  property int retries: 0
  property bool nearLimit: false

  // ---------------------------------------------------------------- records

  Process {
    id: reader
    command: ["sh", "-c", "cd -- \"$1\" 2>/dev/null && exec jq -c . ./*.json 2>/dev/null", "sh", usage.folder]
    stdout: StdioCollector { id: records }
    onExited: { usage.take(records.text); usage.check() }
  }
  function read() { if (enabled2 && folder && !reader.running) reader.running = true }

  function num(v) { v = Number(v); return isFinite(v) && v > 0 ? v : 0 }
  function money(raw, amount) {
    var v = raw && typeof raw === "object" ? Number(raw[amount]) : NaN
    return isFinite(v) && v >= 0 ? v : -1
  }
  function limitsOf(list) {
    return (Array.isArray(list) ? list : []).slice(0, 8).map(l => ({
      label: String(l.label || ""), used: Math.max(0, Math.min(1, num(l.percent))), resetsAt: String(l.resetsAt || "") }))
  }
  function shape(r) {
    var models = Object.keys(r.modelUsage || {}).map(name => {
      var m = r.modelUsage[name] || {}
      return { name: name, tokens: num(m.inputTokens) + num(m.outputTokens) + num(m.cacheReadInputTokens) + num(m.cacheCreationInputTokens) }
    }).filter(m => m.tokens > 0).sort((a, b) => b.tokens - a.tokens)
    var days = (Array.isArray(r.recentDays) ? r.recentDays : []).slice(-7).map(d => ({ date: String(d.date || ""), tokens: num(d.messageCount) }))
    var left = money(r.balance, "remaining"), spent = money(r.spend, "amount")
    return {
      id: String(r.id), name: String(r.name || r.id), plan: String(r.tierLabel || ""), ready: r.ready === true,
      status: String(r.usageStatusText || ""), help: String(r.authHelpText || ""),
      limits: limitsOf(r.limits), stale: r.limitsStale === true,
      balance: left < 0 ? null : { left: left, funded: num(r.balance.funded), currency: String(r.balance.currency || "USD") },
      spend: spent < 0 ? null : { amount: spent, cap: num(r.spend.cap), currency: String(r.spend.currency || "USD"), estimated: r.spend.estimated === true },
      days: days, week: days.reduce((sum, d) => sum + d.tokens, 0), models: models, modelTokens: models.reduce((sum, m) => sum + m.tokens, 0),
      todayTokens: num(r.todayTotalTokens), todayPrompts: num(r.todayPrompts), todaySessions: num(r.todaySessions),
      prompts: num(r.totalPrompts), sessions: num(r.totalSessions), activeDays: num(r.activeDays),
      accounts: (Array.isArray(r.accounts) ? r.accounts : []).map(a => ({ id: String(a.id || ""), label: String(a.label || a.id || ""),
        plan: String(a.plan || ""), active: a.active === true, limits: limitsOf(a.limits) }))
    }
  }
  function worth(p) {
    return p.prompts || p.sessions || p.activeDays || p.todayPrompts || p.todaySessions || p.limits.length
      || p.accounts.length || p.balance || p.spend || (p.ready && p.plan)
  }
  function take(text) {
    var list = [], oldest = 0, again = [], near = false
    text.split("\n").forEach(line => {
      if (!line) return
      try {
        var r = JSON.parse(line)
        if (!r || !r.id) return
        var at = Date.parse(r.updatedAt) || 0
        oldest = oldest ? Math.min(oldest, at) : at
        if (r.retryAdvised === true) again.push(String(r.id))
        var p = shape(r)
        if (p.accounts.length > 1 && p.limits.some(l => l.used >= 0.8)) near = true
        if (worth(p)) list.push(p)
      } catch (e) { console.warn("dynamic-island: usage record:", e) }
    })
    // The busiest first, then those with a limit or balance to watch.
    list.sort((a, b) => b.week - a.week || b.limits.length - a.limits.length || (a.name < b.name ? -1 : 1))
    updatedAt = oldest
    retry = again
    nearLimit = near
    if (JSON.stringify(list) !== JSON.stringify(providers)) providers = list
    loaded = true
  }
  function find(id) { return providers.find(p => p.id === id) || null }

  // ---------------------------------------------------------------- refresh

  Process {
    id: updater
    onExited: usage.read()
  }
  function run(args) {
    if (!enabled2 || updater.running) return false
    updater.command = ["omarchy-agent-usage-update"].concat(args)
    updater.running = true
    return true
  }
  function refresh() { ranAt = Date.now(); return run(["--force"]) }
  // Due: every record older than the interval, ours or the widget's doing. An
  // agent that could not be reached is asked again a few times in between.
  function check() {
    var now = Date.now(), wait = nearLimit ? 180000 : every
    if (watching) wait = Math.min(wait, 180000)
    if (now - updatedAt >= wait && now - ranAt >= wait) {
      ranAt = now
      retries = 0
      run([])
    } else if (retry.length && retries < 5 && now - ranAt >= 60000 * (retries + 1)) {
      retries++
      run(["--limits-only"].concat(retry))
    }
  }
  Timer { interval: 60000; repeat: true; running: usage.enabled2; onTriggered: usage.read() }
  // Not in the shell's first seconds: it has enough to do.
  Timer { interval: 8000; running: usage.enabled2; onTriggered: usage.read() }
  onWatchingChanged: if (watching) { note = ""; read() }

  // ---------------------------------------------------------------- actions

  // Record id → what `omarchy default agent` calls the agent that uses it.
  readonly property var harness: ({ claude: "claude", codex: "codex", copilot: "copilot", grok: "grok", agy: "agy", cursor: "cursor-agent",
    opencode: "opencode", kimi: "kimi", qwen: "qwen", muse: "muse", hermes: "hermes", devin: "devin" })
  readonly property var signIns: [
    { id: "claude", name: "Claude" }, { id: "codex", name: "Codex" }, { id: "agy", name: "Gemini" }, { id: "copilot", name: "Copilot" },
    { id: "cursor", name: "Cursor" }, { id: "grok", name: "Grok" }, { id: "muse", name: "Muse" }, { id: "opencode", name: "OpenCode" },
    { id: "openrouter", name: "OpenRouter" }, { id: "deepseek", name: "DeepSeek" }, { id: "fireworks", name: "Fireworks" },
    { id: "minimax", name: "MiniMax" }, { id: "synthetic", name: "Synthetic" }, { id: "zai", name: "Z.ai" }]
  function canSignIn(id) { return signIns.some(s => s.id === id) }
  // Omarchy's own sign-in, in a terminal: it may ask for a key or a code.
  function signIn(id) {
    if (!canSignIn(id)) return
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "omarchy-agent-account-add " + id])
  }

  property string defaultAgent: ""    // as `omarchy default agent` has it
  FileView {
    id: defaultFile
    path: (Quickshell.env("HOME") || "") + "/.config/omarchy/defaults/agent"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: usage.defaultAgent = text().trim()
    onLoadFailed: usage.defaultAgent = ""
  }
  Process {
    id: action
    property string kind: ""
    onExited: code => {
      usage.note = code === 0 ? "" : kind
      if (code !== 0) return
      if (kind === "default") defaultFile.reload()
      else { usage.ranAt = Date.now(); usage.run(["--limits-only"]) }
    }
  }
  function act(kind, command) {
    if (action.running) return
    note = ""
    action.kind = kind
    action.command = command
    action.running = true
  }
  function makeDefault(id) { if (harness[id]) act("default", ["omarchy-default-agent", "--select", harness[id]]) }
  function useAccount(id, account) {
    if (["claude", "codex", "grok"].indexOf(id) !== -1 && /^[\w.@+][\w.@+-]*$/.test(account)) act("account", ["omarchy-agent-account-use", id, account])
  }
}
