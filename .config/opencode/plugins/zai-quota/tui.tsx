import { Plugin } from "@opencode/plugin/tui"
import { execFile } from "node:child_process"
import { createSignal, For } from "solid-js"

const API = "https://api.z.ai/api/monitor/usage"
const REFRESH_MS = 30_000
// Between turns nothing asks for the quota, so what other tools take from the
// plan would not show
const POLL_MS = 60_000
const BAR_WIDTH = 10
const WARN_AT = 75
const CRITICAL_AT = 90
const WEEK_MS = 7 * 86_400_000
// In points: how far ahead of an even use of the week is only a warning
const DAY_SHARE = 100 / 7

type Limit = {
  type?: string
  usage: number
  currentValue: number
  remaining: number
  percentage: number
  // Absent while the window is idle: it starts, and its clock with it, on the first use.
  nextResetTime?: number
}
type Quota = { level: string; windows: [Limit, Limit] }
type Model = { modelName: string; totalTokens: number }
type Usage = { calls: number; tokens: number; models: Model[] }
type Account = { active?: boolean; value?: { key?: string } }

function run(command: string, args: string[]) {
  return new Promise<string>((resolve, reject) =>
    execFile(command, args, { timeout: 10_000 }, (error, stdout) => (error ? reject(error) : resolve(stdout))),
  )
}

async function storedPlanKey(binary: string) {
  const accounts: Account[] = JSON.parse(await run(binary, ["auth", "export", "zai-coding-plan"]))
  const account = accounts.find((candidate) => candidate.active) ?? accounts[0]
  return account?.value?.key
}

async function planKey() {
  for (const binary of [process.execPath, "opencode"]) {
    try {
      const key = await storedPlanKey(binary)
      if (key) return key
    } catch {}
  }
  return process.env.ZAI_API_KEY
}

// The monitor API wants the key as a bare Authorization header, without "Bearer".
async function request(key: string, path: string, query?: Record<string, string>) {
  const url = new URL(API + path)
  for (const [name, value] of Object.entries(query ?? {})) url.searchParams.set(name, value)
  const response = await fetch(url, {
    headers: { Authorization: key, "Accept-Language": "en-US,en" },
    signal: AbortSignal.timeout(10_000),
  })
  if (!response.ok) throw new Error(`Z.ai answered HTTP ${response.status}`)
  const body = await response.json()
  if (!body.success) throw new Error("Z.ai returned no data")
  return body.data
}

async function fetchQuota(key: string): Promise<Quota> {
  const data = await request(key, "/quota/limit")
  const credits = data.limits.filter((limit: Limit) => limit.type === "CREDIT_LIMIT")
  const counted = (limit: Limit) => [limit.usage, limit.currentValue, limit.remaining, limit.percentage].every(Number.isFinite)
  // The shorter window always has the smaller allowance, whatever order they come in.
  const windows = (credits.length > 0 ? credits : data.limits).filter(counted).sort((a: Limit, b: Limit) => a.usage - b.usage)
  if (windows.length < 2) throw new Error("Z.ai returned fewer than two windows")
  const whole = (limit: Limit) => ({ ...limit, percentage: Math.floor(limit.percentage) })
  return { level: data.level, windows: [whole(windows[0]), whole(windows[1])] }
}

// The monitor API reads these timestamps as Asia/Shanghai wall-clock time, whatever this machine's zone is.
const shanghaiClock = (time: number) => new Date(time + 8 * 3_600_000).toISOString().slice(0, 19).replace("T", " ")

async function fetchUsage(key: string): Promise<Usage> {
  const now = Date.now()
  const data = await request(key, "/model-usage", {
    startTime: shanghaiClock(now - 86_400_000),
    endTime: shanghaiClock(now + 3_600_000),
  })
  const total = data.totalUsage ?? {}
  return { calls: total.totalModelCallCount ?? 0, tokens: total.totalTokensUsage ?? 0, models: total.modelSummaryList ?? [] }
}

const explain = (error: unknown) => (error instanceof Error ? error.message : String(error))

function createTracker(getKey: () => Promise<string | undefined>) {
  const [quota, setQuota] = createSignal<Quota>()
  const [usage, setUsage] = createSignal<Usage>()
  const [error, setError] = createSignal<string>()
  let key: Promise<string | undefined> | undefined
  let lastQuotaFetch = 0
  let quotaInFlight: Promise<void> | undefined
  let usageInFlight: Promise<void> | undefined
  let resetTimer: ReturnType<typeof setTimeout> | undefined

  // An unresolved key is not kept, so connecting the plan later is picked up.
  const token = async () => {
    const value = await (key ??= getKey())
    if (!value) key = undefined
    return value
  }

  const loadQuota = async () => {
    try {
      const value = await token()
      if (!value) throw new Error("OpenCode isn't connected to the Z.AI Coding Plan. Run /connect to add it.")
      const next = await fetchQuota(value)
      setQuota(next)
      setError(undefined)
      clearTimeout(resetTimer)
      const resets = Math.min(...next.windows.map((limit) => limit.nextResetTime ?? Infinity))
      const delay = Math.max(REFRESH_MS, resets - Date.now() + 5_000)
      if (Number.isFinite(delay)) resetTimer = setTimeout(() => refreshQuota(true), delay)
    } catch (cause) {
      setError(explain(cause))
    }
  }

  const loadUsage = async () => {
    const value = await token()
    if (!value) return
    setUsage(await fetchUsage(value))
  }

  const refreshQuota = (force = false) => {
    if (!force && Date.now() - lastQuotaFetch < REFRESH_MS) return quotaInFlight
    lastQuotaFetch = Date.now()
    return (quotaInFlight ??= loadQuota().finally(() => (quotaInFlight = undefined)))
  }

  const refreshUsage = () => (usageInFlight ??= loadUsage().finally(() => (usageInFlight = undefined)))

  return {
    quota,
    usage,
    error,
    refreshQuota,
    refreshUsage,
    dispose: () => clearTimeout(resetTimer),
  }
}

const grouped = (n: number) => n.toLocaleString("en-US")
const compact = (n: number) => (n >= 1e6 ? `${(n / 1e6).toFixed(1)}M` : n >= 1e3 ? `${Math.round(n / 1e3)}K` : String(n))

function bar(percentage: number) {
  const filled = Math.min(BAR_WIDTH, Math.max(0, Math.round((percentage / 100) * BAR_WIDTH)))
  return "█".repeat(filled) + "░".repeat(BAR_WIDTH - filled)
}

const clock = (time: number) => new Date(time).toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" })
const dayClock = (time: number) =>
  new Date(time).toLocaleString(undefined, { weekday: "short", hour: "numeric", minute: "2-digit" })

function span(ms: number) {
  const minutes = Math.max(0, Math.ceil(ms / 60_000))
  const days = Math.floor(minutes / 1_440)
  const hours = Math.floor((minutes % 1_440) / 60)
  const mins = minutes % 60
  if (days > 0) return `${days}d${hours > 0 ? `${hours}h` : ""}`
  if (hours > 0) return `${hours}h${mins > 0 ? `${mins}m` : ""}`
  return `${mins}m`
}

// Points the week's use is off an even one, the share of its seven days already gone. Rounded here, so
// that its colour is of the number shown.
function offEven(limit: Limit, at: number) {
  const left = (limit.nextResetTime ?? 0) - at
  if (left <= 0) return undefined
  return Math.round(limit.percentage - 100 * Math.max(0, 1 - left / WEEK_MS))
}

const signed = (points: number) => `${points > 0 ? "+" : ""}${points}%`

export default Plugin.define({
  id: "zai-quota.cli",
  setup(context) {
    const tracker = createTracker(planKey)
    const [now, setNow] = createSignal(Date.now())
    const tick = setInterval(() => setNow(Date.now()), 20_000)
    const muted = context.theme.text.muted
    const tone = (percentage: number) => {
      const feedback = context.theme.text.feedback
      if (percentage >= CRITICAL_AT) return feedback.error.base
      if (percentage >= WARN_AT) return feedback.warning.base
      return muted
    }
    const pace = (off: number) => {
      const feedback = context.theme.text.feedback
      if (off > DAY_SHARE) return feedback.error.base
      if (off > 0) return feedback.warning.base
      return feedback.success.base
    }

    const footer = () => {
      const current = tracker.quota()
      if (!current) return null
      const [short, long] = current.windows
      const at = now()
      // An idle 5-hour window has no reset time yet: its five hours start on the first use.
      const hours = short.nextResetTime ? span(short.nextResetTime - at) : "5h"
      const off = offEven(long, at)
      return (
        <text fg={tone(Math.max(short.percentage, long.percentage))}>
          {`GLM 5h ${short.percentage}% (${hours}) · wk ${long.percentage}%`}
          {off !== undefined && <span style={{ fg: pace(off) }}>{` ${signed(off)} (${span(long.nextResetTime! - at)})`}</span>}
        </text>
      )
    }
    context.ui.slot({ append: "prompt.footer.status", render: footer })
    context.ui.slot({ append: "home.footer.status", render: footer })

    // Two short lines per window: the dialog is sixty columns wide, whatever the terminal's.
    const windowRows = (label: string, limit: Limit, off?: number) => {
      const color = tone(limit.percentage)
      const until = limit.nextResetTime ? limit.nextResetTime - Date.now() : undefined
      const resets = until === undefined ? "5h after first use" : `${until > 86_400_000 ? dayClock(limit.nextResetTime) : clock(limit.nextResetTime)}, in ${span(until)}`
      const share = `${limit.percentage}%`.padStart(4)
      return (
        <box flexDirection="column">
          <box flexDirection="row">
            <text fg={muted}>{label.padEnd(8)}</text>
            <text>{`${grouped(limit.currentValue)} of ${grouped(limit.usage)} used`.padEnd(24)}</text>
            <text fg={color}>{`${share} ${bar(limit.percentage)}`}</text>
            {off !== undefined && <text fg={pace(off)}>{` ${signed(off)}`}</text>}
          </box>
          <text fg={muted}>{`${" ".repeat(8)}${grouped(limit.remaining)} left · resets ${resets}`}</text>
        </box>
      )
    }

    const lastDay = (day: Usage | undefined) =>
      day && (
        <box flexDirection="column">
          <text> </text>
          <text>{`Last 24 hours: ${grouped(day.calls)} ${day.calls === 1 ? "call" : "calls"} · ${compact(day.tokens)} tokens`}</text>
          <For each={day.models}>
            {(model) => (
              <box flexDirection="row">
                <text fg={muted}>{model.modelName.padEnd(18)}</text>
                <text>{compact(model.totalTokens)}</text>
              </box>
            )}
          </For>
        </box>
      )

    const dialog = () => {
      const current = tracker.quota()
      const title = ` Z.AI Coding Plan${current?.level ? ` · ${current.level[0].toUpperCase()}${current.level.slice(1)}` : ""} `
      return (
        <box border title={title} flexDirection="column" paddingLeft={1} paddingRight={2}>
          {current ? (
            <box flexDirection="column">
              {windowRows("5-hour", current.windows[0])}
              {windowRows("Week", current.windows[1], offEven(current.windows[1], Date.now()))}
            </box>
          ) : (
            <text fg={muted}>{tracker.error() ?? "Reading the plan quota…"}</text>
          )}
          {lastDay(tracker.usage())}
        </box>
      )
    }

    let whileOpen: ReturnType<typeof setInterval> | undefined
    const refreshOpen = () => {
      tracker.refreshQuota(true)
      tracker.refreshUsage().catch(() => {})
    }
    const show = () => {
      refreshOpen()
      clearInterval(whileOpen)
      whileOpen = setInterval(refreshOpen, REFRESH_MS)
      context.ui.dialog.show(dialog, () => clearInterval(whileOpen))
    }

    context.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "zai-quota.show",
          title: "Z.AI plan quota",
          description: "Credits left, reset times and the last day's usage",
          palette: true,
          slash: { name: "quota" },
          run: show,
        },
      ],
    }))

    const afterTurn = () => tracker.refreshQuota()
    const stops = [
      context.data.on("session.step.ended", afterTurn),
      context.data.on("session.execution.succeeded", afterTurn),
      context.data.on("session.execution.failed", afterTurn),
      context.data.on("session.execution.interrupted", afterTurn),
    ]
    const fallback = setInterval(() => tracker.refreshQuota(true), POLL_MS)
    tracker.refreshQuota()

    return () => {
      stops.forEach((stop) => stop())
      clearInterval(whileOpen)
      clearInterval(fallback)
      clearInterval(tick)
      tracker.dispose()
    }
  },
})
