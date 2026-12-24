import { Plugin } from "@opencode/plugin/tui"
import { createEffect } from "solid-js"
import { execFile } from "node:child_process"
import { homedir } from "node:os"
import { join } from "node:path"

// Gives tmux the last message of the session in the active tab, once its turn
// is over, to offer what it has to copy. See ~/.tmux/agent-clips.sh.
const SCRIPT = join(homedir(), ".tmux", "agent-clips.sh")

type Part = { type: string; text?: string }

function save(message: string) {
  execFile(SCRIPT, ["save"], { timeout: 5_000 }, () => {}).stdin?.end(message)
}

export default Plugin.define({
  id: "tmux-clips.cli",
  setup(context) {
    if (!process.env.TMUX_PANE) return

    let saved: string | undefined

    // Runs again whenever another tab gets the focus, or a turn moves on. While
    // one runs only the kind of the last message is read, not its text
    createEffect(() => {
      const route = context.ui.router.current()
      if (route?.type !== "session") return

      const messages = context.data.session.message.list(route.sessionID)
      const end = messages.at(-1)
      if (end?.type !== "idle" || end.id === saved) return
      saved = end.id

      const answer = messages.findLast((message) => message.type === "assistant")
      const text = answer?.content.flatMap((part: Part) => (part.type === "text" ? [part.text] : [])).join("\n\n")
      if (text) save(text)
    })
  },
})
