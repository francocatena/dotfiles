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
    // Each with the session that asks.
    const asks = new Map<string, string>()
    const ask = (id: string, sessionID: string) => {
      asks.set(id, sessionID)
      mark("blocked")
    }
    const answer = (id: string) => {
      asks.delete(id)
      if (asks.size === 0) mark("working")
    }
    // What a session asked goes with it when it fails or is interrupted.
    const withdraw = (sessionID: string) =>
      asks.forEach((asker, id) => {
        if (asker === sessionID) answer(id)
      })
    const isSubagent = (sessionID: string) => Boolean(context.data.session.get(sessionID)?.parentID)
    const finish = (sessionID: string) => {
      if (asks.size === 0 && !isSubagent(sessionID)) mark("done")
    }

    const stops = [
      context.data.on("permission.asked", (event) => ask(event.data.id, event.data.sessionID)),
      context.data.on("permission.replied", (event) => answer(event.data.requestID)),
      context.data.on("form.created", (event) => ask(event.data.form.id, event.data.form.sessionID)),
      context.data.on("form.replied", (event) => answer(event.data.id)),
      context.data.on("form.cancelled", (event) => answer(event.data.id)),
      context.data.on("session.execution.started", (event) => {
        if (asks.size === 0 && !isSubagent(event.data.sessionID)) mark("working")
      }),
      context.data.on("session.execution.succeeded", (event) => finish(event.data.sessionID)),
      context.data.on("session.execution.failed", (event) => {
        withdraw(event.data.sessionID)
        finish(event.data.sessionID)
      }),
      // Interrupting it yourself is not news, and stops its subagents too.
      context.data.on("session.execution.interrupted", (event) => {
        if (event.data.reason === "user" && !isSubagent(event.data.sessionID)) {
          asks.clear()
          mark("clear")
          return
        }
        withdraw(event.data.sessionID)
        if (event.data.reason !== "user") finish(event.data.sessionID)
      }),
    ]

    return () => {
      stops.forEach((stop) => stop())
      mark("clear")
    }
  },
})
