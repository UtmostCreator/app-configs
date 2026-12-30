#!/usr/bin/env bash
# Body of `mise run lint:shell`.
#
# 1. bash -n on tracked .sh files and selected shell helpers and hook
#    dispatchers, one file per call. `bash -n a b`
#    only parses a (b is just an argument), and the old task also hid failures
#    behind `|| echo`, so broken scripts passed.
#    Chezmoi *.tmpl scripts with a shell shebang are rendered with
#    `chezmoi execute-template` and the output is checked the same way;
#    chezmoi is required (the task fails without it) when any such template
#    exists.
# 2. ShellCheck on the same .sh files and helpers. The curated list below is
#    checked at every level. The others are checked for warnings and errors,
#    without SC2034 and SC2154 (a variable set in one file and read in another),
#    and as Bash when they have no shebang. A missing shellcheck fails the task:
#    a lint that silently skips is not a passing lint.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: bash ops/lint-shell.sh [-h|--help]
bash -n and ShellCheck over every shell script (read-only); takes no other arguments.
USAGE
}
case "$#:${1:-}" in
  0:) ;;
  1:-h | 1:--help) usage; exit 0 ;;
  *) printf 'lint-shell: unknown argument(s): %s\n' "$*" >&2; usage >&2; exit 2 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "[lint:shell] shellcheck not found; nothing was linted." >&2
  echo "[lint:shell] Install: shellcheck is provided by nix/modules/home/dev.nix; run sys-update." >&2
  exit 1
fi

# Committed *.sh files plus extensionless ~/.local/bin helpers and git hook
# dispatchers (ops/githooks/) with a POSIX shell shebang (python and other interpreters are skipped).
files=()
while IFS= read -r -d '' f; do files+=("$f"); done < <(git ls-files -z -- '*.sh')
while IFS= read -r -d '' f; do
  [[ "$f" == *.tmpl || "$f" == *.sh ]] && continue
  head -n1 "$f" 2>/dev/null | grep -qE '^#!.*\b(ba)?sh\b' && files+=("$f")
done < <(git ls-files -z -- 'home/dot_local/bin/executable_*' 'ops/githooks/*')

failed=0
for f in "${files[@]}"; do
  if ! out="$(bash -n "$f" 2>&1)"; then
    printf '[lint:shell] syntax error: %s\n%s\n' "$f" "$out" >&2
    failed=$((failed + 1))
  fi
done
echo "[lint:shell] bash -n: ${#files[@]} files, $failed with syntax errors"

# Committed chezmoi templates whose first line is a shell shebang. They are
# rendered with stub data and an empty config, then syntax-checked.
tmpls=()
while IFS= read -r -d '' f; do
  head -n1 "$f" 2>/dev/null | grep -qE '^#!.*\b(ba)?sh\b' && tmpls+=("$f")
done < <(git ls-files -z -- 'home/*.tmpl')
if ((${#tmpls[@]})); then
  if ! command -v chezmoi >/dev/null 2>&1; then
    echo "[lint:shell] chezmoi not found; ${#tmpls[@]} shell templates were not checked." >&2
    exit 1
  fi
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' EXIT
  : >"$work/chezmoi.toml"
  tfailed=0
  for f in "${tmpls[@]}"; do
    if ! out="$(chezmoi execute-template --config "$work/chezmoi.toml" --source home \
      --override-data '{"name":"T","email":"t@e.t","signingKey":""}' <"$f" 2>&1 >"$work/rendered.sh")"; then
      printf '[lint:shell] template render error: %s\n%s\n' "$f" "$out" >&2
      tfailed=$((tfailed + 1))
    elif ! out="$(bash -n "$work/rendered.sh" 2>&1)"; then
      printf '[lint:shell] syntax error in rendered template: %s\n%s\n' "$f" "$out" >&2
      tfailed=$((tfailed + 1))
    fi
  done
  failed=$((failed + tfailed))
  echo "[lint:shell] bash -n (rendered): ${#tmpls[@]} templates, $tfailed failed"
fi

# The two largest scripts take half of the time, so they start first.
curated=(
  ops/update-all.sh ops/install.sh
  ops/snapshot-home.sh ops/validate-config.sh ops/update-version-report.sh
  ops/lib/update-facts.sh ops/lib/update-ui.sh ops/lib/profile-conflicts.sh
  ops/lib/heavy-queue.sh ops/lib/selection.sh ops/lib/install-record.sh ops/lib/selection-facts.sh ops/lib/selection-diff.sh ops/lib/selection-preview.sh
  ops/doctor.sh ops/flake-check.sh
  ops/ci.sh ops/ci-local.sh ops/ci-release.sh ops/ci-security.sh
  ops/niri/deployment-state.sh
  ops/hooks/pre-push.sh ops/lib/committed-security.sh ops/lib/bootstrap-nix.sh
  ops/cleanup.sh ops/readiness.sh
  ops/system-setup.sh ops/vscode-extensions.sh ops/install-qmd.sh
  ops/detect-os-disks.sh ops/syncthing-obsidian-stignore.sh
  ops/detect-host.sh ops/lint-shell.sh ops/run-bats.sh ops/wsl-check.sh
  ops/seed-personal-yaml.sh ops/unix/ssh-agent-setup.sh ops/audit.sh
  ops/install-git-hooks.sh ops/uninstall.sh ops/hooks/post-merge.sh
  ops/githooks/_lefthook.sh ops/githooks/pre-commit ops/githooks/commit-msg
  ops/githooks/pre-push ops/githooks/post-merge
)
present=()
for f in "${curated[@]}"; do [[ -f "$f" ]] && present+=("$f"); done
# Triples: result file, script, how strictly to check it. The curated ones go first.
jobs=()
n=0
for f in ${present[@]+"${present[@]}"}; do jobs+=("$n" "$f" all); n=$((n + 1)); done
listed=" ${present[*]-} "
for f in "${files[@]}"; do
  [[ "$listed" == *" $f "* ]] && continue
  jobs+=("$n" "$f" warnings); n=$((n + 1))
done
if ((n)); then
  # Four files at a time. Each result goes to its own file and is printed in list order.
  sc="$(mktemp -d)"
  trap 'rm -rf "$sc" ${work:+"$work"}' EXIT
  # shellcheck disable=SC2016  # expanded by the inner shell
  printf '%s\0' "${jobs[@]}" | xargs -0 -n 3 -P 4 bash -c '
    opts=(-x)
    if [[ "$3" == warnings ]]; then
      opts+=(-S warning -e "SC2034,SC2154")
      head -n1 "$2" | grep -q "^#!" || opts+=(-s bash)
    fi
    shellcheck "${opts[@]}" "$2" >"$0/$1" 2>&1 && : >"$0/$1.ok"' "$sc" || true
  sc_failed=0
  for ((i = 0; i < n; i++)); do
    [[ ! -s "$sc/$i" ]] || cat "$sc/$i"
    [[ -e "$sc/$i.ok" ]] || sc_failed=1   # a check that never ran counts as failed
  done
  failed=$((failed + sc_failed))
  echo "[lint:shell] shellcheck: $n files"
fi

((failed == 0))
