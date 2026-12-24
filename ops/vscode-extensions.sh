#!/usr/bin/env bash
# Install the curated VS Code extension set shipped by this repository.
# Idempotent: already-installed extensions are skipped.

set -euo pipefail

MODE="apply"
for arg in "$@"; do
  case "$arg" in
    --dry-run) MODE="dry-run" ;;
    -h|--help)
      sed -n '2,34p' "$0"
      exit 0
      ;;
    *) printf '[vscode-extensions:error] unknown arg: %s\n' "$arg" >&2; exit 1 ;;
  esac
done

log() { printf '[vscode-extensions:%s] %s\n' "$MODE" "$*"; }

# On WSL2 `code` is the Windows VS Code command, so an install from here could
# change the Windows side. Stop before looking for it (T-0037).
host="${HOST_PROFILE:-$(bash "$(dirname "${BASH_SOURCE[0]}")/detect-host.sh" 2>/dev/null || echo unknown)}"
if [[ "$host" == wsl ]]; then
  log "skipped on WSL2: manage extensions in VS Code on Windows (Settings Sync)"
  exit 0
fi

find_code() {
  if command -v code >/dev/null 2>&1; then
    command -v code
    return 0
  fi

  # macOS Homebrew cask installs the CLI here even when shell PATH has not been
  # refreshed yet. Keep this as a fallback so bootstrap/install can run directly
  # after nix-darwin applies the cask.
  local macos_code="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
  if [[ -x "$macos_code" ]]; then
    printf '%s\n' "$macos_code"
    return 0
  fi

  return 1
}

extensions=(
  alefragnani.bookmarks
  amiralizadeh9480.laravel-extra-intellisense
  anan.jetbrains-darcula-theme
  anthropic.claude-code
  austenc.tailwind-docs
  bmewburn.vscode-intelephense-client
  bradlc.vscode-tailwindcss
  bruno-api-client.bruno
  christian-kohler.npm-intellisense
  christian-kohler.path-intellisense
  codingyu.laravel-goto-view
  davidanson.vscode-markdownlint
  dbaeumer.vscode-eslint
  docker.docker
  dotenv.dotenv-vscode
  eamodio.gitlens
  ecmel.vscode-html-css
  editorconfig.editorconfig
  esbenp.prettier-vscode
  firsttris.vscode-jest-runner
  formulahendry.auto-close-tag
  github.vscode-github-actions
  github.vscode-pull-request-github
  gruntfuggly.todo-tree
  hbenl.vscode-test-explorer
  htmlhint.vscode-htmlhint
  humao.rest-client
  k--kato.intellij-idea-keybindings
  mechatroner.rainbow-csv
  mehedidracula.php-namespace-resolver
  mhutchie.git-graph
  ms-azuretools.vscode-containers
  ms-playwright.playwright
  ms-vscode-remote.remote-containers
  ms-vscode-remote.remote-wsl
  ms-vscode.test-adapter-converter
  ms-vscode.vscode-typescript-next
  naumovs.color-highlight
  neilbrayfield.php-docblocker
  nuxtr.nuxtr-vscode
  onecentlin.laravel-blade
  open-southeners.laravel-pint
  pkief.material-icon-theme
  pranaygp.vscode-css-peek
  recca0120.vscode-phpunit
  redhat.vscode-yaml
  ryannaddy.laravel-artisan
  shufo.vscode-blade-formatter
  sonarsource.sonarlint-vscode
  streetsidesoftware.code-spell-checker
  stylelint.vscode-stylelint
  tamasfe.even-better-toml
  tyriar.lorem-ipsum
  unifiedjs.vscode-mdx
  usernamehw.errorlens
  vue.volar
  xdebug.php-debug
  xyz.local-history
)

if ! code_bin="$(find_code)"; then
  log "code CLI not found; skipping VS Code extension install"
  exit 0
fi

log "code CLI: $code_bin"

if ! installed="$("$code_bin" --list-extensions)"; then
  printf 'FAIL  vscode-extensions  cannot list the installed extensions; nothing was installed\n      investigate: %q --list-extensions\n' "$code_bin" >&2
  exit 1
fi
installed="$(tr '[:upper:]' '[:lower:]' <<<"$installed")"
missing=()
i=0
# tr rather than a bash 4 case expansion: install.sh runs this with macOS's bash 3.2.
while IFS= read -r lower_extension; do
  [[ $'\n'"$installed"$'\n' == *$'\n'"$lower_extension"$'\n'* ]] || missing+=("${extensions[$i]}")
  i=$((i + 1))
done < <(printf '%s\n' "${extensions[@]}" | tr '[:upper:]' '[:lower:]')

if (( ${#missing[@]} == 0 )); then
  log "all ${#extensions[@]} curated extensions already installed"
  exit 0
fi

if [[ "$MODE" == "dry-run" ]]; then
  log "would install ${#missing[@]} missing extensions:"
  printf '  %s\n' "${missing[@]}"
  exit 0
fi

for extension in "${missing[@]}"; do
  log "installing $extension"
  "$code_bin" --install-extension "$extension"
done

log "installed ${#missing[@]} missing extensions"
