import { Plugin } from "@opencode/plugin/tui"
import { execFile } from "node:child_process"
import { homedir } from "node:os"
import { join } from "node:path"

// Tells tmux what OpenCode is doing in its window (working, waiting for you,
// done); the status line shows it. See ~/.tmux/agent-attention.sh.
const SCRIPT = join(homedir(), ".tmux", "agent-attention.sh")

function mark(state: "working" | "blocked" | "done" | "clear") {
  if (!process.env.TMUX_PANE) return
  execFile(SCRIPT, [state], { timeout: 5_000 }, () => {})
}

export default Plugin.define({
  id: "tmux-attention.cli",
  setup(context) {
    // Permissions and questions still waiting for an answer, subagents' included.
    const asks = new Set<string>()
    const ask = (id: string) => {
      asks.add(id)
      mark("blocked")
    }
    const answer = (id: string) => {
      asks.delete(id)
      if (asks.size === 0) mark("working")
    }
    const isSubagent = (sessionID: string) => Boolean(context.data.session.get(sessionID)?.parentID)
    const finish = (sessionID: string) => {
      if (asks.size === 0 && !isSubagent(sessionID)) mark("done")
    }

    const stops = [
      context.data.on("permission.asked", (event) => ask(event.data.id)),
      context.data.on("permission.replied", (event) => answer(event.data.requestID)),
      context.data.on("form.created", (event) => ask(event.data.form.id)),
      context.data.on("form.replied", (event) => answer(event.data.id)),
      context.data.on("form.cancelled", (event) => answer(event.data.id)),
      context.data.on("session.execution.started", (event) => {
        if (asks.size === 0 && !isSubagent(event.data.sessionID)) mark("working")
      }),
      context.data.on("session.execution.succeeded", (event) => finish(event.data.sessionID)),
      context.data.on("session.execution.failed", (event) => finish(event.data.sessionID)),
      // Interrupting it yourself is not news.
      context.data.on("session.execution.interrupted", (event) => {
        if (event.data.reason !== "user") finish(event.data.sessionID)
        else if (!isSubagent(event.data.sessionID)) mark("clear")
      }),
    ]

    return () => {
      stops.forEach((stop) => stop())
      mark("clear")
    }
  },
})
