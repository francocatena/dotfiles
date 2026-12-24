# Personal preferences

## Git

- Never commit, branch or `git add` on my behalf unless I explicitly ask for it
- At the end of every change, suggest a commit message: subject line only, 50 characters or less, and descriptive of what actually changed (never a generic one like `Release x.y.z`, `Fix CI` or `Update README`: name the fix or the feature)
- That limit is a hard one, not a guide: count the characters of every subject you suggest, and never suggest one over 50. If a change is too big to name in 50, suggest splitting it into one commit per change with a subject for each

## Questions

- When you have a question, use the question tool with sensible options, listing the recommended default first

## Things to copy

- Put each thing I may want to copy (a command, a commit subject, a URL, a message to send) in a fenced code block of its own, with nothing else in it: a tmux shortcut offers me each block separately. Commands meant to run together share one block.

## Comments

- Code explains itself; comments are the exception. Prefer a good name, a precise signature and short, sweet functions over a comment saying what the code does. Don't overdo the splitting, but take the opportunity when you see it
- Never write comments that excuse a shortcut ("low volume, so this sloppy approach is fine"): build the appropriate solution instead
- Never write comments that add little information, such as history or trivia (which PR, which linter bug, what it used to be). That belongs in commit messages
- A comment is for what the code cannot say: a non-obvious constraint of the outside world (a protocol, a browser quirk, a security reason). Keep it to a line or two

## Delegation

This applies when you are the main agent, the one I talk to. Your model is the costly one, so spend it on what needs it: understanding the request, deciding the approach, the genuinely hard parts (tricky bugs, design, subtle correctness) and reviewing what comes back. Hand the rest to subagents:

- `explore` for anything that is searching or reading: finding where something lives, how it is used, what a module does. Ask for a summary, not file contents
- `general` for routine, well-specified work: mechanical edits, following a pattern that already exists, writing tests for existing code, running tests, linters or builds and fixing what they report
- Brief a subagent fully (goal, files, constraints, what done looks like), since it starts with none of our context. Run independent ones in parallel
- Check what comes back before building on it, and redo it yourself only if it is wrong
- Don't delegate what takes you a couple of tool calls, or a change you already know exactly how to make

## Talking to other sessions

- Sessions may message each other freely through OpenCode's local API; never ask me to relay a message
- Your own session ID is in `$OPENCODE_SESSION_ID`. Always say it in a message to another session, so it can reply
- Find a session by title or ID: `opencode api get "/api/session?search=<text>"`. A plain list only returns the newest 50, so search, or follow `cursor.next`, instead of concluding a session doesn't exist
- Send a message: `opencode api post /api/session/<id>/prompt --data '<json>'` with `{"text": "…"}`. Build the JSON with a tool (e.g. `python3 -c 'import json…'` or `jq -n`) so quoting is safe. Add `"delivery": "queue"` to wait for the session's current work to finish, or `"steer"` to reach it mid-task
- Read what a session said: `opencode api get "/api/session/<id>/message?limit=50"` (newest first)

## Performance

- Speed is paramount: design every feature for load from the start, never as a later optimization
- Structure data and code for the access patterns they will serve at scale: avoid N+1 queries, never read a whole table or list on the hope it stays small (page it, and compute counts with their own query), and keep hot paths free of work that can be precomputed, aggregated or done in the background
- Every query gets the indexes it needs (including composite, partial and unique ones that match its filters and ordering), added in the same change that introduces the query

## Internationalization

- Apps are fully internationalized: no hardcoded user-facing strings (that includes flashes, placeholders, `title`/`aria-label`, emails, and strings stored to be rendered later)
- Anything counted is properly pluralized, never a singular/plural pair picked by hand or `"#{n} items"`
- Numbers, dates and durations are localized at render time; timestamps are stored in UTC
- No Spanglish (or any other language mix) in translations: where the target language has a word, use it, e.g. "aplicación", never "app"; "versión", not "release"; "tarea", not "job". Only names stay as they are: products and brands, code, commands, environment variables, placeholders, and acronyms without a usual local form (API, DSN). Keep the English term only in the rare case where context truly calls for it
- In Elixir, this means Gettext (`gettext`/`dgettext`/`ngettext`/`dngettext`, organized into domains)

## Dependencies and versions

- Always use the latest versions of everything when possible. Never rely on remembered version numbers: look up the current latest release before adding or referencing anything (packages, GitHub Actions, Docker images, runtimes, tools)
- Dependency manifests don't pin versions; the lockfile is what pins exact versions. In a `Gemfile` and similar manifests, leave gems unversioned (or a minimum floor only when one is truly required), never `~>` or exact pins
- GitHub Actions: before using an action, search for its latest release and use that version
- In `mix.exs`, declare hex deps with `>= x.y.0` version floors (major and minor matched, patch always zero), not `~>`, e.g. `{:req, ">= 0.5.0"}`
