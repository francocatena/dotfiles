// Tests for the OpenCode plugins, with OpenCode, Solid, the programs they run
// and the network stood in for
//
//   bun test ./test/opencode.test.ts

import { afterEach, beforeEach, expect, mock, setSystemTime, test } from "bun:test"
import { homedir } from "node:os"

process.env.TMUX_PANE = "%1"
delete process.env.ZAI_API_KEY

let calls: string[][] = []
let accounts: unknown = []
let written: string[] = []
let effects: (() => void)[] = []

mock.module("node:child_process", () => ({
  execFile: (command: string, args: string[], _options: unknown, done: (error: unknown, stdout: string) => void) => {
    calls.push([command.replace(homedir(), "~"), ...args])
    done(null, JSON.stringify(accounts))
    return { stdin: { end: (input: string) => written.push(input) } }
  },
}))
mock.module("@opencode/plugin/tui", () => ({ Plugin: { define: (plugin: unknown) => plugin } }))
mock.module("solid-js", () => ({
  createEffect: (effect: () => void) => {
    effects.push(effect)
    effect()
  },
  createSignal: (value: unknown) => [() => value, (next: unknown) => (value = next)],
  For: ({ each, children }: any) => each.map(children),
}))
// Elements stay as they are written; components run
const element = (type: any, props: any) => (typeof type === "function" ? type(props) : { type, props })
for (const name of ["react/jsx-runtime", "react/jsx-dev-runtime"])
  mock.module(name, () => ({ jsx: element, jsxs: element, jsxDEV: element }))

const load = async (name: string) => (await import(`../.config/opencode/plugins/${name}/tui.tsx`)).default
const attention = await load("tmux-attention")
const clips = await load("tmux-clips")
const directory = await load("tmux-directory")
const title = await load("tmux-title")
const quota = await load("zai-quota")

const text = (node: any): string =>
  Array.isArray(node) ? node.map(text).join("\n") : typeof node === "object" ? text(node?.props?.children ?? "") : String(node ?? "")

function opencode() {
  const handlers: Record<string, ((event: any) => void)[]> = {}
  const app = {
    sessions: {} as Record<string, any>,
    messages: {} as Record<string, any[]>,
    route: { type: "home" } as any,
    slots: {} as Record<string, () => any>,
    commands: [] as any[],
    dialog: undefined as undefined | (() => any),
    closeDialog: () => {},
    emit: (name: string, data: unknown = {}) => handlers[name]?.forEach((handler) => handler({ data })),
    // Solid runs the effects again when what they read changes
    show: (route: any) => {
      app.route = route
      effects.forEach((effect) => effect())
    },
    context: {
      data: {
        on: (name: string, handler: (event: any) => void) => {
          ;(handlers[name] ??= []).push(handler)
          return () => (handlers[name] = handlers[name].filter((other) => other !== handler))
        },
        session: {
          get: (id: string) => app.sessions[id],
          message: { list: (id: string) => app.messages[id] ?? [] },
        },
      },
      theme: { text: { muted: "muted", feedback: { error: { base: "error" }, warning: { base: "warning" }, success: { base: "success" } } } },
      ui: {
        router: { current: () => app.route },
        slot: ({ append, render }: any) => (app.slots[append] = render),
        dialog: { show: (render: () => any, close: () => void) => Object.assign(app, { dialog: render, closeDialog: close }) },
      },
      keymap: { layer: (layer: () => any) => app.commands.push(...layer().commands) },
    },
  }
  return app
}

let app: ReturnType<typeof opencode>
let stop: undefined | (() => void)
const start = (plugin: any) => (stop = plugin.setup(app.context))

beforeEach(() => {
  calls = []
  written = []
  effects = []
  app = opencode()
  app.sessions = { main: {}, child: { parentID: "main" } }
})

afterEach(() => {
  stop?.()
  stop = undefined
  setSystemTime()
})

// tmux-attention: the last state told, and how many were

const marks = () => {
  expect(calls.every(([command]) => command === "~/.tmux/agent-attention.sh")).toBe(true)
  return calls.map(([, state]) => state).join(" ")
}

test("a turn works, then is done", () => {
  start(attention)
  app.emit("session.execution.started", { sessionID: "main" })
  app.emit("session.execution.succeeded", { sessionID: "main" })
  expect(marks()).toBe("working done")
})

test("a failed turn is done too", () => {
  start(attention)
  app.emit("session.execution.failed", { sessionID: "main" })
  expect(marks()).toBe("done")
})

test("subagents do not start nor finish the turn", () => {
  start(attention)
  for (const name of ["started", "succeeded", "failed"]) app.emit(`session.execution.${name}`, { sessionID: "child" })
  for (const reason of ["user", "other"]) app.emit("session.execution.interrupted", { sessionID: "child", reason })
  expect(marks()).toBe("")
})

test("only the last answer lifts the block", () => {
  start(attention)
  app.emit("permission.asked", { id: "p1" })
  app.emit("form.created", { form: { id: "f1" } })
  app.emit("permission.replied", { requestID: "p1" })
  app.emit("session.execution.started", { sessionID: "main" })
  app.emit("session.execution.succeeded", { sessionID: "main" })
  expect(marks()).toBe("blocked blocked")
  app.emit("form.replied", { id: "f1" })
  expect(marks()).toBe("blocked blocked working")
})

test("a form cancelled counts as answered", () => {
  start(attention)
  app.emit("form.created", { form: { id: "f1" } })
  app.emit("form.cancelled", { id: "f1" })
  expect(marks()).toBe("blocked working")
})

test("an interrupt of yours clears, another one is news", () => {
  start(attention)
  app.emit("session.execution.interrupted", { sessionID: "main", reason: "user" })
  app.emit("session.execution.interrupted", { sessionID: "main", reason: "shutdown" })
  expect(marks()).toBe("clear done")
})

test("what a session asked goes with it", () => {
  start(attention)
  app.emit("permission.asked", { id: "p1", sessionID: "child" })
  app.emit("form.created", { form: { id: "f1", sessionID: "main" } })
  app.emit("session.execution.interrupted", { sessionID: "child", reason: "user" })
  expect(marks()).toBe("blocked blocked")
  app.emit("session.execution.failed", { sessionID: "main" })
  expect(marks()).toBe("blocked blocked working done")
})

test("an interrupt of yours leaves no question behind", () => {
  start(attention)
  app.emit("permission.asked", { id: "p1", sessionID: "child" })
  app.emit("session.execution.interrupted", { sessionID: "main", reason: "user" })
  app.emit("session.execution.started", { sessionID: "main" })
  expect(marks()).toBe("blocked clear working")
})

test("leaving clears the mark and stops listening", () => {
  start(attention)
  stop?.()
  stop = undefined
  app.emit("session.execution.started", { sessionID: "main" })
  expect(marks()).toBe("clear")
})

// tmux-clips

const says = (...texts: string[]) => ({
  type: "assistant",
  content: [{ type: "reasoning", text: "hmm" }, ...texts.map((text) => ({ type: "text", text })), { type: "tool" }],
})

test("the last message is given once its turn is over, for the active tab", () => {
  const active = { type: "session", sessionID: "a" }
  app.messages = { a: [{ type: "user" }, says("Looking"), says("One", "Two")], b: [says("Other"), { type: "idle", id: "i2" }] }
  start(clips)
  app.show(active)
  expect(written).toEqual([])
  app.messages.a.push({ type: "idle", id: "i1" })
  app.show(active)
  app.show(active)
  expect(written).toEqual(["One\n\nTwo"])
  app.show({ type: "session", sessionID: "b" })
  app.show({ type: "home" })
  app.show(active)
  expect(written).toEqual(["One\n\nTwo", "Other", "One\n\nTwo"])
  expect(calls).toEqual(Array(3).fill(["~/.tmux/agent-clips.sh", "save"]))
})

test("a turn that says nothing gives nothing", () => {
  app.messages = { a: [{ type: "idle", id: "i1" }], b: [says(), { type: "idle", id: "i2" }] }
  start(clips)
  for (const sessionID of ["a", "b", "not loaded"]) app.show({ type: "session", sessionID })
  expect(calls).toEqual([])
})

// tmux-directory

const set = ["tmux", "set-option", "-p", "-t", "%1"]

test("the directory follows the active tab", () => {
  app.sessions = { a: { location: { directory: "/a" } }, b: { location: { directory: "/b" } } }
  start(directory)
  expect(calls).toEqual([])
  app.show({ type: "session", sessionID: "a" })
  app.show({ type: "session", sessionID: "a" })
  app.show({ type: "session", sessionID: "not loaded" })
  app.show({ type: "session", sessionID: "b" })
  app.show({ type: "home" })
  app.show({ type: "home" })
  expect(calls).toEqual([
    [...set, "@opencode_directory", "/a"],
    [...set, "@opencode_directory", "/b"],
    [...set, "-u", "@opencode_directory"],
  ])
})

test("leaving forgets the directory", () => {
  start(directory)
  stop?.()
  stop = undefined
  expect(calls).toEqual([[...set, "-u", "@opencode_directory"]])
})

// tmux-title

test("the window is named after the active tab, once it has a title", () => {
  app.sessions = {
    a: { title: " Fix login " },
    b: { title: "New session - 2026-01-02T03:04:05.678Z" },
    c: { title: "New session - ideas" },
  }
  start(title)
  for (const sessionID of ["a", "a", "not loaded", "b", "c"]) app.show({ type: "session", sessionID })
  app.show({ type: "home" })
  expect(calls).toEqual([
    ["~/.tmux/agent-title.sh", "Fix login"],
    ["~/.tmux/agent-title.sh"],
    ["~/.tmux/agent-title.sh", "New session - ideas"],
    ["~/.tmux/agent-title.sh"],
  ])
})

// zai-quota

const NOW = Date.UTC(2026, 0, 2, 3, 4, 5)
const HOUR = 3_600_000
const limit = (usage: number, percentage: number, resets?: number) => ({
  type: "CREDIT_LIMIT",
  usage,
  currentValue: (usage * percentage) / 100,
  remaining: usage - (usage * percentage) / 100,
  percentage,
  nextResetTime: resets === undefined ? undefined : NOW + resets,
})

let requests: { url: URL; key: string }[]
let limits: unknown[]
let answer: () => Response

async function startQuota() {
  setSystemTime(NOW)
  start(quota)
  await settled()
}

const settled = () => new Promise((resolve) => setTimeout(resolve, 5))
const footer = () => app.slots["prompt.footer.status"]()
const shownIn = (node: any) => [node.props.children].flat().filter(Boolean)
const footerText = () => shownIn(footer()).map(text).join("")

beforeEach(() => {
  requests = []
  accounts = [{ value: { key: "old" } }, { active: true, value: { key: "test-key" } }]
  limits = [limit(20_000, 30, 50 * HOUR), limit(1_000, 12, 2 * HOUR + 60_000)]
  answer = () => Response.json({ success: true, data: { level: "pro", limits } })
  globalThis.fetch = (async (input: URL, init: any) => {
    const url = new URL(input)
    requests.push({ url, key: init.headers.Authorization })
    if (url.pathname.endsWith("/model-usage"))
      return Response.json({
        success: true,
        data: {
          totalUsage: {
            totalModelCallCount: 1,
            totalTokensUsage: 2_500_000,
            modelSummaryList: [{ modelName: "glm", totalTokens: 1_500 }],
          },
        },
      })
    return answer()
  }) as any
})

test("the footer shows both windows, the shorter first", async () => {
  await startQuota()
  expect(footerText()).toBe("GLM 5h 12% (2h1m) · wk 30% -40% (2d2h)")
  expect(footer().props.fg).toBe("muted")
  expect(requests.map(({ key }) => key)).toEqual(["test-key"])
})

test("other kinds of limits are left out, and an idle window has no reset", async () => {
  limits = [{ type: "OTHER", usage: 1, currentValue: 0, remaining: 1, percentage: 99 }, limit(20_000, 30), limit(1_000, 0)]
  await startQuota()
  expect(footerText()).toBe("GLM 5h 0% (5h) · wk 30%")
})

test("the footer's colour follows the fuller window", async () => {
  for (const [percentage, colour] of [[74, "muted"], [75, "warning"], [90, "error"]] as const) {
    limits = [limit(1_000, 1), limit(20_000, percentage)]
    await startQuota()
    expect(footer().props.fg).toBe(colour)
    stop?.()
  }
})

test("the week's use is told against an even one, half of it at 84 hours", async () => {
  const minute = 60_000
  for (const [percentage, left, off, colour] of [
    [50, 84 * HOUR, "0%", "success"],
    [50, 84 * HOUR + 50 * minute, "0%", "success"],
    [50, 84 * HOUR + 51 * minute, "+1%", "warning"],
    [50, 84 * HOUR + 1_461 * minute, "+14%", "warning"],
    [50, 84 * HOUR + 1_462 * minute, "+15%", "error"],
    [30, 84 * HOUR, "-20%", "success"],
    [0, 7 * 24 * HOUR, "0%", "success"],
  ] as const) {
    limits = [limit(1_000, 1), limit(20_000, percentage, left)]
    await startQuota()
    const [, week] = shownIn(footer())
    expect(text(week)).toStartWith(` ${off} (`)
    expect(week.props.style.fg).toBe(colour)
    app.commands[0].run()
    await settled()
    expect(text(app.dialog!())).toContain(`░ ${off}`.slice(1))
    app.closeDialog()
    stop?.()
  }
})

test("percentages are shown whole", async () => {
  limits = [limit(1_000, 12.9), limit(20_000, 30.5, 84 * HOUR)]
  await startQuota()
  expect(footerText()).toBe("GLM 5h 12% (5h) · wk 30% -20% (3d12h)")
})

test("a week whose reset is past shows only its percentage", async () => {
  limits = [limit(1_000, 1), limit(20_000, 30, -1)]
  await startQuota()
  expect(footerText()).toBe("GLM 5h 1% (5h) · wk 30%")
})

test("without a plan there is no footer, and /quota tells why", async () => {
  accounts = []
  await startQuota()
  expect(footer()).toBeNull()
  expect(requests).toEqual([])
  app.commands[0].run()
  await settled()
  expect(text(app.dialog!())).toContain("Run /connect")
  app.closeDialog()
})

test("what Z.ai refuses is told", async () => {
  answer = () => new Response("", { status: 500 })
  await startQuota()
  app.commands[0].run()
  await settled()
  expect(text(app.dialog!())).toContain("Z.ai answered HTTP 500")
  app.closeDialog()
})

test("/quota shows the windows and the last day", async () => {
  await startQuota()
  expect(app.commands[0].slash).toEqual({ name: "quota" })
  app.commands[0].run()
  await settled()

  const dialog = app.dialog!()
  expect(dialog.props.title).toBe(" Z.AI Coding Plan · Pro ")
  const shown = text(dialog)
  expect(shown).toContain("120 of 1,000 used")
  expect(shown).toContain(" 12% █░░░░░░░░░")
  expect(shown).toContain("14,000 left")
  expect(shown).toContain("Last 24 hours: 1 call · 2.5M tokens")
  expect(shown).toContain("2K")

  // Asked in Shanghai's time, an hour past now
  const { searchParams } = requests.find(({ url }) => url.pathname.endsWith("/model-usage"))!.url
  expect(searchParams.get("startTime")).toBe("2026-01-01 11:04:05")
  expect(searchParams.get("endTime")).toBe("2026-01-02 12:04:05")
  app.closeDialog()
})

test("a turn's end refreshes, at most every 30 seconds", async () => {
  await startQuota()
  app.emit("session.step.ended")
  await settled()
  expect(requests.length).toBe(1)
  setSystemTime(NOW + 31_000)
  app.emit("session.step.ended")
  app.emit("session.execution.succeeded")
  await settled()
  expect(requests.length).toBe(2)
})
