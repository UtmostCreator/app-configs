#!/usr/bin/env bash
set -euo pipefail

msg_file="${1:-}"
if [[ -z "$msg_file" || ! -f "$msg_file" ]]; then
    echo "[hook] FAIL  commit-msg file missing" >&2
    exit 1
fi

msg="$(head -n 1 "$msg_file")"

# Messages git generates itself are not authored subjects.
if [[ "$msg" =~ ^(Merge|Revert|Rebase)\  || "$msg" =~ ^(fixup|squash|amend)!\  ]]; then
    exit 0
fi

if [[ "$msg" =~ ^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\(.+\))?:\ .+ ]]; then
    exit 0
fi

cat >&2 <<EOF
[hook] FAIL  commit message: expected type(scope): summary
       got: $msg
       types: feat fix docs style refactor perf test build ci chore revert
Your text is kept. Next: git commit -e -F "\$(git rev-parse --git-path COMMIT_EDITMSG)"
EOF
exit 1
