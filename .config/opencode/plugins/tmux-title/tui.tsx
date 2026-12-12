import { Plugin } from "@opencode/plugin/tui"
import { createEffect } from "solid-js"
import { execFile } from "node:child_process"
import { homedir } from "node:os"
import { join } from "node:path"

// Names the tmux window after the session in the active tab, once it has a
// title, and follows the tabs as you switch. See ~/.tmux/agent-title.sh.
const SCRIPT = join(homedir(), ".tmux", "agent-title.sh")

// What a session is called until it gets a title of its own
const UNTITLED = /^(New session|Child session) - \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/

function tellTmux(title?: string) {
  if (!process.env.TMUX_PANE) return
  execFile(SCRIPT, title ? [title] : [], { timeout: 5_000 }, () => {})
}

export default Plugin.define({
  id: "tmux-title.cli",
  setup(context) {
    if (!process.env.TMUX_PANE) return

    let told: string | undefined
    const tell = (title?: string) => {
      if (title === told) return
      told = title
      tellTmux(title)
    }

    // Runs again whenever another tab gets the focus, or its title changes
    createEffect(() => {
      const route = context.ui.router.current()
      if (route?.type !== "session") return tell()

      // A tab that was just focused has no session for a moment
      const session = context.data.session.get(route.sessionID)
      if (!session) return

      const title = session.title?.trim()
      tell(title && !UNTITLED.test(title) ? title : undefined)
    })

    return () => tellTmux()
  },
})
