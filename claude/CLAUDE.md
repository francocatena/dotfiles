Never commit, stage, push or otherwise change git history; after each change, suggest a commit subject of 50 characters or less and the `git add` commands for me to run.

Never apply or destroy infrastructure (`tofu apply`, `./apply.sh` without `-d`) unless I say "apply authorized" in this session, and never publish or release.

Never point tests or experiments at production or staging hosts, and never put secrets in commands or output.
