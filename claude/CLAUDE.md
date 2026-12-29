Never commit, stage, push or otherwise change git history unless I explicitly ask for it; after each change, suggest a commit subject of 50 characters or less and the `git add` commands for me to run. When everything goes in one commit, suggest `git add -A` instead of listing paths; list paths only when the changes split into several commits.

Never apply or destroy infrastructure (`tofu apply`, `./apply.sh` without `-d`) unless I say "apply authorized" in this session, and never publish or release.

Every infrastructure change lives in the repo: in OpenTofu when possible, otherwise as a versioned script run from there. Never do one only by hand.

Never point tests or experiments at production or staging hosts, and never put secrets in commands or output.

Put each thing I may want to copy (a command, a commit subject, a URL, a message to send) in a fenced code block of its own, with nothing else in it: a tmux shortcut offers me each block separately. Commands meant to run together share one block.

In every Phoenix app, use LiveView patching wherever possible: changes inside a page are patches, moving between LiveViews of one live_session is navigate, and a full request only where one is needed. handle_params loads only what the new address changed.

After every push, watch its CI run until it ends, deploy included. If it fails, find the cause and fix it without waiting to be told.

Run anything heavy (test suites, builds, browsers, measurements) with `nice -n 15`, and full test suites through `~/.dotfiles/bin/heavy`. Give containers a CPU and memory limit. Run one heavy thing at a time, and close test browsers, servers and containers as soon as you're done.
