// OpenCode -> Dynamic Island bridge.
//
// Installed by `dynamic-island-agent-setup opencode` as a symlink in
// ~/.config/opencode/plugins/. Reports session activity to the island over
// its unix socket and forwards permission requests: the island's answer is
// sent back through OpenCode's API while OpenCode's own prompt stays live, so
// answering in either place works. Without a running island it does nothing.
//
// OpenCode 2 calls setup(), OpenCode 1 (1.18.29 or newer) calls server().

import fs from "node:fs"
import net from "node:net"
import path from "node:path"

const runtime = process.env.XDG_RUNTIME_DIR || `/run/user/${process.getuid?.() ?? 1000}`
const SOCK = path.join(runtime, "dynamic-island", "agents.sock")

// The socket sits in a directory only this user can use; anything else is
// not the island, and gets nothing.
function islandRunning() {
  try {
    const uid = process.getuid()
    for (const dir of [runtime, path.dirname(SOCK)]) {
      const st = fs.lstatSync(dir)
      if (!st.isDirectory() || st.uid !== uid || st.mode & 0o077) return false
    }
    const st = fs.lstatSync(SOCK)
    return st.isSocket() && st.uid === uid
  } catch { return false }
}

function send(msg, { waitForReply = false } = {}) {
  if (!islandRunning()) return Promise.resolve(null)
  return new Promise((resolve) => {
    let buf = ""
    let settled = false
    const finish = (value) => {
      if (settled) return
      settled = true
      socket.destroy()
      resolve(value)
    }
    const socket = net.createConnection(SOCK)
    socket.setEncoding("utf8")
    socket.on("error", () => finish(null))
    socket.on("close", () => finish(null))
    socket.on("connect", () => socket.write(JSON.stringify(msg) + "\n"))
    socket.on("data", (chunk) => {
      buf += chunk
      const nl = buf.indexOf("\n")
      if (nl === -1) return
      const line = buf.slice(0, nl)
      if (!waitForReply) return finish(line)
      try { finish(JSON.parse(line)) } catch { finish(null) }
    })
    if (!waitForReply) setTimeout(() => finish(null), 1000)
  })
}

// PID chain from a process up to init (the same walk as bin/dynamic-island-hook),
// so the island can find the terminal window and notice when the session exits.
function ancestors(from = process.pid, limit = 16) {
  const pids = []
  let pid = from
  while (pid > 1 && pids.length < limit) {
    pids.push(pid)
    try {
      const stat = fs.readFileSync(`/proc/${pid}/stat`, "utf8")
      pid = parseInt(stat.slice(stat.lastIndexOf(")") + 2).split(" ")[1], 10)
    } catch { break }
  }
  return pids
}

// OpenCode 2 runs plugins in a background service, away from any terminal: the
// session's window is the one of the client open in its folder. With several
// there (or none) it is not known, and no window is better than a wrong one.
function terminalClient(directory) {
  const isClient = (pid) => {
    try {
      const argv = fs.readFileSync(`/proc/${pid}/cmdline`, "utf8").split("\0")
      return (path.basename(argv[0]) === "opencode" || fs.readFileSync(`/proc/${pid}/comm`, "utf8").trim() === "opencode")
        && argv[1] !== "serve" && fs.readlinkSync(`/proc/${pid}/fd/0`).startsWith("/dev/pts/")
    } catch { return false }
  }
  // A private server (--standalone) is a child of its client.
  const parent = ancestors().find(isClient)
  if (parent) return parent
  const found = fs.readdirSync("/proc").filter((pid) => {
    try { return /^\d+$/.test(pid) && fs.readlinkSync(`/proc/${pid}/cwd`) === directory && isClient(pid) } catch { return false }
  })
  return found.length === 1 ? Number(found[0]) : 0
}

const timestamp = () => Math.round(performance.timeOrigin * 1000 + performance.now() * 1000)

// Everything is capped: the island reads each line whole.
const cap = (v, n) => String(v ?? "").slice(0, n)
const lines = (v, n) => cap(v, 4000).split("\n").slice(0, n)

function describe(tool, args = {}) {
  const file = args.filePath ?? args.path   // OpenCode 1, 2
  if (tool === "bash" || tool === "shell") return [cap(args.description || "Command", 80), cap(args.command, 600)]
  if (tool === "edit") return [cap(file, 160), cap(`- ${lines(args.oldString, 6).join("\n- ")}\n+ ${lines(args.newString, 6).join("\n+ ")}`, 700)]
  if (tool === "write") return [cap(file, 160), cap(lines(args.content, 8).join("\n"), 600)]
  if (tool === "read") return [cap(file, 160), ""]
  if (tool === "glob" || tool === "grep") return [cap(args.pattern, 160), cap(args.path, 160)]
  if (tool === "webfetch") return [cap(args.url, 160), ""]
  const first = Object.values(args).find((v) => typeof v === "string") || ""
  return [cap(first, 160), cap(JSON.stringify(args), 400)]
}

// ---------------------------------------------------------------- OpenCode 1

const server = async ({ client, directory }) => {
  const cwd = directory || process.cwd()
  const pids = ancestors()
  const children = new Set()   // subagent sessions: parts of their parent, not rows of their own
  const base = () => ({
    agent: "opencode",
    cwd,
    project: path.basename(cwd) || cwd,
    pids,
    agentPid: process.pid,
    ts: timestamp(),
  })
  const busy = new Set()

  async function respond(sessionID, permissionID, behavior) {
    const response = behavior === "always" ? "always" : behavior === "deny" ? "reject" : "once"
    const opts = { path: { id: sessionID, permissionID }, body: { response } }
    if (typeof client.postSessionIdPermissionsPermissionId === "function") return client.postSessionIdPermissionsPermissionId(opts)
    if (client.permission?.respond) return client.permission.respond({ sessionID, permissionID, response })
    if (client.permission?.reply) return client.permission.reply({ requestID: permissionID, reply: response })
  }

  async function onPermission(p) {
    const sessionID = p.sessionID
    const permissionID = p.id
    if (!sessionID || !permissionID) return
    const [title, detail] = describe(p.type || p.permission || "", p.metadata || {})
    const reply = await send({
      ...base(), event: "PermissionRequest", session: sessionID,
      request: `opencode-${permissionID}`, tool: p.type || p.permission || "permission",
      title: cap(p.title || title, 160), detail, canAlways: true,
    }, { waitForReply: true })
    // "pass" means it was answered in OpenCode itself: nothing to send.
    if (!reply || !["allow", "always", "deny"].includes(reply.behavior)) return
    try { await respond(sessionID, permissionID, reply.behavior) } catch {
      // The island already showed "allowed": say it did not get through.
      send({ ...base(), event: "Question", session: sessionID, message: "Could not send the answer: answer in OpenCode" })
    }
  }

  return {
    event: async ({ event }) => {
      const p = event.properties || {}
      const sid = p.sessionID || p.info?.id
      if (sid && children.has(sid) && event.type !== "permission.updated" && event.type !== "permission.asked" && event.type !== "permission.replied") return
      switch (event.type) {
        case "session.created":
          if (p.info?.parentID) children.add(p.info.id)
          else send({ ...base(), event: "SessionStart", session: p.info?.id || p.sessionID })
          break
        case "session.deleted":
          send({ ...base(), event: "SessionEnd", session: p.info?.id || p.sessionID })
          break
        case "session.status":
          if (p.status?.type === "busy" && !busy.has(p.sessionID)) {
            busy.add(p.sessionID)
            send({ ...base(), event: "UserPromptSubmit", session: p.sessionID })
          } else if (p.status?.type === "idle" && busy.has(p.sessionID)) {
            busy.delete(p.sessionID)
            send({ ...base(), event: "Stop", session: p.sessionID })
          }
          break
        case "session.error":
          // Without this a failed turn would spin until the process exits.
          if (busy.has(p.sessionID)) {
            busy.delete(p.sessionID)
            send({ ...base(), event: "StopFailure", session: p.sessionID, error: cap(p.error?.data?.message || p.error?.name, 200) })
          }
          break
        case "session.idle":
          if (busy.has(p.sessionID)) {
            busy.delete(p.sessionID)
            send({ ...base(), event: "Stop", session: p.sessionID })
          }
          break
        case "permission.updated":
        case "permission.asked":
          onPermission(p)
          break
        case "permission.replied":
          // Answered in OpenCode itself: close the island's request.
          send({ ...base(), event: "PermissionResolved", session: p.sessionID,
            request: `opencode-${p.permissionID || p.requestID || p.id}` })
          break
      }
    },
    "tool.execute.before": async (input, output) => {
      if (children.has(input.sessionID)) return
      const [title, detail] = describe(input.tool, output?.args || {})
      send({ ...base(), event: "PreToolUse", session: input.sessionID, tool: input.tool, title, detail })
    },
    "tool.execute.after": async (input) => {
      if (children.has(input.sessionID)) return
      send({ ...base(), event: "PostToolUse", session: input.sessionID, tool: input.tool })
    },
  }
}

// ---------------------------------------------------------------- OpenCode 2

// The tools each permission action stands for: only then does the call itself
// describe the request. Any other (external_directory…) is about its resources.
const ACTION_TOOLS = { edit: ["edit", "write", "patch"] }

const setup = async (ctx) => {
  const here = ctx.location.directory
  const sessions = new Map()   // id -> { root, directory }
  const calls = new Map()      // running tool calls: id -> { sessionID, tool, input }

  // The row a session belongs to: a subagent is part of its topmost parent.
  async function lookup(id) {
    if (!sessions.has(id)) {
      let info = await ctx.session.get({ sessionID: id })
      const directory = info.location.directory
      while (info.parentID) info = await ctx.session.get({ sessionID: info.parentID })
      sessions.set(id, { root: info.id, directory })
    }
    return sessions.get(id)
  }

  // There is one instance of this plugin per folder, and each hears the events
  // of all of them: only the session's own folder reports it.
  async function mine(id) {
    try {
      const s = await lookup(id)
      return s.directory === here ? s : null
    } catch { return null }   // deleted meanwhile
  }

  function report(session, event, fields = {}, options) {
    const agentPid = terminalClient(here)
    return send({
      agent: "opencode", cwd: here, project: path.basename(here) || here,
      pids: agentPid ? ancestors(agentPid) : [], agentPid, ts: timestamp(),
      event, session, ...fields,
    }, options)
  }

  async function onPermission(root, p) {
    const call = calls.get(p.source?.id)
    const known = call && (ACTION_TOOLS[p.action] || [p.action]).includes(call.tool)
    const [title, detail] = known ? describe(call.tool, call.input)
      : [cap(p.resources.join(", "), 160), cap(p.message, 600)]
    const reply = await report(root, "PermissionRequest", {
      request: `opencode-${p.id}`, tool: known ? call.tool : p.action, title, detail, canAlways: true,
    }, { waitForReply: true })
    // "pass" means it was answered in OpenCode itself: nothing to send.
    const decision = { allow: "once", always: "always", deny: "reject" }[reply?.behavior]
    if (!decision) return
    try { await ctx.permission.reply({ sessionID: p.sessionID, requestID: p.id, decision }) } catch {
      // The island already showed "allowed": say it did not get through.
      report(root, "Question", { message: "Could not send the answer: answer in OpenCode" })
    }
  }

  async function onEvent({ type, data }) {
    const id = data.sessionID
    if (type === "session.deleted") {
      // Too late to look it up; ending a session the island does not know is harmless.
      const known = sessions.get(id)
      sessions.delete(id)
      if (!known || (known.directory === here && known.root === id)) report(id, "SessionEnd")
      return
    }
    if (type === "session.moved") sessions.delete(id)
    const s = await mine(id)
    if (!s) return
    if (type === "permission.asked") return void onPermission(s.root, data)
    if (type === "permission.replied") return void report(s.root, "PermissionResolved", { request: `opencode-${data.requestID}` })
    if (type.startsWith("session.execution.")) {
      // A declined call never reaches execute.after.
      for (const [call, c] of calls) if (c.sessionID === id) calls.delete(call)
    }
    if (s.root !== id) return
    switch (type) {
      case "session.created": report(id, "SessionStart"); break
      case "session.execution.started": report(id, "UserPromptSubmit"); break
      case "session.execution.succeeded": report(id, "Stop"); break
      case "session.execution.failed":
        report(id, "StopFailure", { error: cap(data.error?.message || data.error?.type, 200) })
        break
      case "session.execution.interrupted":
        if (data.reason !== "superseded") report(id, "Interrupt")   // else the next turn is already on
        break
    }
  }

  await ctx.tool.hook("execute.before", async (event) => {
    calls.set(event.id, { sessionID: event.sessionID, tool: event.tool, input: event.input })
    const s = await mine(event.sessionID)
    if (s?.root !== event.sessionID) return
    const [title, detail] = describe(event.tool, event.input || {})
    report(s.root, "PreToolUse", { tool: event.tool, title, detail })
  })
  await ctx.tool.hook("execute.after", async (event) => {
    calls.delete(event.id)
    const s = await mine(event.sessionID)
    if (s?.root === event.sessionID) report(s.root, "PostToolUse", { tool: event.tool })
  })

  const controller = new AbortController()
  const types = ["session.created", "session.deleted", "session.moved", "session.execution.started",
    "session.execution.succeeded", "session.execution.failed", "session.execution.interrupted",
    "permission.asked", "permission.replied"]
  void (async () => {
    for await (const event of ctx.event.subscribe({ types, signal: controller.signal })) {
      try { await onEvent(event) } catch (e) { console.error("dynamic-island:", e) }
    }
  })().catch((e) => { if (!controller.signal.aborted) console.error("dynamic-island:", e) })
  return () => controller.abort()
}

export default { id: "dynamic-island", setup, server }
