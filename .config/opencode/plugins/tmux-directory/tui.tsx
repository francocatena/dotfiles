import { Plugin } from "@opencode/plugin/tui"
import { createEffect } from "solid-js"
import { execFile } from "node:child_process"

// Tells tmux the directory of the session in the active tab, as the pane option
// @opencode_directory: a new split or window then starts there rather than
// where OpenCode was launched. ~/.tmux.conf reads it through @start-directory
const PANE = process.env.TMUX_PANE

function tellTmux(directory?: string) {
  if (!PANE) return
  const scope = ["set-option", "-p", "-t", PANE]
  const args = directory
    ? [...scope, "@opencode_directory", directory]
    : [...scope, "-u", "@opencode_directory"]
  execFile("tmux", args, { timeout: 5_000 }, () => {})
}

export default Plugin.define({
  id: "tmux-directory.cli",
  setup(context) {
    if (!PANE) return

    let told: string | undefined
    // Runs again whenever another tab gets the focus
    createEffect(() => {
      const route = context.ui.router.current()
      if (route?.type !== "session") {
        if (told !== undefined) {
          told = undefined
          tellTmux()
        }
        return
      }

      // A tab that was just focused has no session for a moment
      const session = context.data.session.get(route.sessionID)
      if (!session) return

      const directory = session.location?.directory
      if (directory === told) return
      told = directory
      tellTmux(directory)
    })

    return () => tellTmux()
  },
})
