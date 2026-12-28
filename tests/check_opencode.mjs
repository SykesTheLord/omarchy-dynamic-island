// The OpenCode plugin against a fake island socket and a fake plugin context.
// Event payloads are the ones OpenCode 2.6.7 sends.
import assert from "node:assert/strict"
import { spawn } from "node:child_process"
import fs from "node:fs"
import net from "node:net"
import os from "node:os"
import path from "node:path"
import { pathToFileURL } from "node:url"

const box = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "island-opencode-")))
const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
const until = async (what, fn) => {
  for (let i = 0; i < 150; i++) { const v = fn(); if (v) return v; await sleep(20) }
  assert.fail(`timed out: ${what}`)
}

process.env.XDG_RUNTIME_DIR = path.join(box, "run")
fs.mkdirSync(path.join(box, "run/dynamic-island"), { recursive: true, mode: 0o700 })
for (const d of ["a", "b"]) fs.mkdirSync(path.join(box, d))
const A = path.join(box, "a"), B = path.join(box, "b")

const got = []
let verdict = "always"
const island = net.createServer((s) => {
  s.on("error", () => {})
  s.once("data", (d) => {
    const m = JSON.parse(d)
    got.push(m)
    s.end(m.event === "PermissionRequest" ? JSON.stringify({ behavior: verdict }) + "\n" : "ok\n")
  })
})
await new Promise((r) => island.listen(path.join(box, "run/dynamic-island/agents.sock"), r))

// A terminal client open in folder a, as /proc shows it.
fs.copyFileSync("/usr/bin/sleep", path.join(box, "opencode"))
fs.chmodSync(path.join(box, "opencode"), 0o755)
const terminal = spawn("script", ["-qfc", `exec ${box}/opencode 60`, "/dev/null"], { cwd: A, stdio: ["pipe", "ignore", "ignore"] })

const sessions = {
  ses_a: { id: "ses_a", location: { directory: A } },
  ses_child: { id: "ses_child", parentID: "ses_a", location: { directory: A } },
  ses_b: { id: "ses_b", location: { directory: B } },
}
const replies = [], instances = []
function context(directory) {
  const queue = [], hooks = {}
  let wake = () => {}
  instances.push({ hooks, push: (e) => { queue.push(e); wake() } })
  return {
    location: { directory },
    session: { get: async ({ sessionID }) => { if (!sessions[sessionID]) throw new Error("not found"); return sessions[sessionID] } },
    permission: { reply: async (r) => { replies.push(r) } },
    tool: { hook: async (name, fn) => { hooks[name] = fn } },
    event: {
      async *subscribe({ signal }) {
        signal.addEventListener("abort", () => wake())
        while (!signal.aborted) {
          if (queue.length) yield queue.shift()
          else await new Promise((r) => { wake = r })
        }
      },
    },
  }
}
// Every instance receives every folder's events.
const emit = (type, data) => instances.forEach((i) => i.push({ type, data }))
const events = (name) => got.filter((m) => m.event === name)

try {
  const copy = path.join(box, "plugin.mjs")
  fs.copyFileSync(new URL("../agents/opencode/dynamic-island.js", import.meta.url), copy)
  const plugin = (await import(pathToFileURL(copy))).default
  assert.equal(typeof plugin?.id, "string", "OpenCode 2 needs a default export with an id")
  assert.equal(typeof plugin.setup, "function")
  assert.equal(typeof plugin.server, "function", "OpenCode 1 calls server()")
  const v1 = await plugin.server({ client: {}, directory: A })
  assert.equal(typeof v1.event, "function")

  const client = await until("terminal client", () => fs.readdirSync("/proc").find((p) => {
    try { return /^\d+$/.test(p) && fs.readlinkSync(`/proc/${p}/exe`) === path.join(box, "opencode") } catch { return false }
  }))
  const stop = [await plugin.setup(context(A)), await plugin.setup(context(B))]
  const [a, b] = instances

  // One report per turn, though both instances hear it; tied to the terminal.
  emit("session.execution.started", { sessionID: "ses_a" })
  await until("prompt", () => events("UserPromptSubmit").length)
  await sleep(100)
  assert.equal(events("UserPromptSubmit").length, 1)
  let m = events("UserPromptSubmit")[0]
  assert.deepEqual([m.agent, m.session, m.cwd, m.project, m.agentPid], ["opencode", "ses_a", A, "a", Number(client)])
  assert.equal(m.pids[0], Number(client))
  assert.ok(m.pids.includes(terminal.pid), "chain leads up to the terminal")

  // Tools, and the permission of one: described from the call, answered through the API.
  await a.hooks["execute.before"]({ tool: "edit", sessionID: "ses_a", id: "call_1", input: { path: "f.txt", oldString: "one", newString: "two" } })
  m = await until("tool", () => events("PreToolUse")[0])
  assert.deepEqual([m.tool, m.title, m.detail], ["edit", "f.txt", "- one\n+ two"])
  const ask = (id, sessionID, over = {}) => emit("permission.asked", { id, sessionID, action: "edit", resources: ["f.txt"], source: { type: "tool", messageID: "m", id: "call_1" }, ...over })
  ask("per_1", "ses_a")
  await until("reply", () => replies.length)
  await sleep(100)
  assert.deepEqual(replies, [{ sessionID: "ses_a", requestID: "per_1", decision: "always" }])
  m = events("PermissionRequest")[0]
  assert.deepEqual([m.request, m.title, m.detail, m.canAlways], ["opencode-per_1", "f.txt", "- one\n+ two", true])

  // A different permission raised by the same call shows what it is about.
  verdict = "deny"
  ask("per_2", "ses_a", { action: "external_directory", resources: ["/etc/*"] })
  await until("second reply", () => replies.length === 2)
  assert.equal(replies[1].decision, "reject")
  assert.equal(events("PermissionRequest")[1].title, "/etc/*")

  // Answered in OpenCode: nothing is sent back.
  verdict = "pass"
  ask("per_3", "ses_child")
  m = await until("subagent request", () => events("PermissionRequest")[2])
  assert.equal(m.session, "ses_a", "a subagent asks on its parent's row")
  emit("permission.replied", { sessionID: "ses_child", requestID: "per_3", reply: "once" })
  m = await until("resolved", () => events("PermissionResolved")[0])
  assert.deepEqual([m.request, m.session], ["opencode-per_3", "ses_a"])
  assert.equal(replies.length, 2)

  await a.hooks["execute.after"]({ tool: "edit", sessionID: "ses_a", id: "call_1", input: {}, status: "completed" })
  await until("tool end", () => events("PostToolUse").length)

  // Subagents are not sessions of their own.
  const before = got.length
  emit("session.execution.started", { sessionID: "ses_child" })
  await a.hooks["execute.before"]({ tool: "read", sessionID: "ses_child", id: "call_2", input: { path: "x" } })
  emit("session.execution.succeeded", { sessionID: "ses_child" })
  await sleep(150)
  assert.equal(got.length, before)

  // How a turn can end.
  emit("session.execution.succeeded", { sessionID: "ses_a" })
  await until("stop", () => events("Stop").length)
  emit("session.execution.failed", { sessionID: "ses_a", error: { type: "provider.invalid-request", message: "boom" } })
  assert.equal((await until("failure", () => events("StopFailure")[0])).error, "boom")
  emit("session.execution.interrupted", { sessionID: "ses_a", reason: "superseded" })
  emit("session.execution.interrupted", { sessionID: "ses_b", reason: "user" })
  m = await until("interrupt", () => events("Interrupt")[0])
  assert.deepEqual([m.session, m.cwd], ["ses_b", B])
  assert.ok(!m.agentPid && !m.pids.length, "no client in folder b: no window rather than a wrong one")
  assert.equal(events("Interrupt").length, 1)

  // A deleted session can no longer be looked up.
  delete sessions.ses_a
  emit("session.deleted", { sessionID: "ses_a" })
  await until("end", () => events("SessionEnd").length)
  await sleep(100)
  assert.deepEqual(events("SessionEnd").map((e) => e.session), ["ses_a"])

  // Unloaded: silent.
  await Promise.all(stop.map((f) => f()))
  const total = got.length
  emit("session.execution.started", { sessionID: "ses_b" })
  await sleep(150)
  assert.equal(got.length, total)
  console.log("ok")
} finally {
  terminal.stdin.end()
  terminal.kill()
  island.close()
  fs.rmSync(box, { recursive: true, force: true })
}
process.exit(0)
