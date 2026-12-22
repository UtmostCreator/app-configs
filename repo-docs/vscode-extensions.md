---
documentation:
  schema_version: 1
  id: DOC-0098
  kind: reference
  status: active
  summary: "Review the VS Code extension inventory"
  review:
    approval_ref: unknown
    summary_by: agent
---

# VS Code Extensions

Workflow:

1. VS Code user settings + keybindings are chezmoi-managed at:
   - Linux desktop: `~/.config/Code/User/`
   - macOS: `~/Library/Application Support/Code/User/`
   - WSL2: not managed. VS Code is the Windows app + Remote-WSL, which reads
     user settings from `%APPDATA%\Code\User` on Windows (keep them in sync
     with Settings Sync); the WSL server only reads
     `~/.vscode-server/data/Machine/settings.json`. `home/.chezmoiignore`
     skips `~/.config/Code` on the `wsl` host profile.

   Sources live under `home/dot_config/Code/User/` and
   `home/Library/Application Support/Code/User/` in the repo. VS Code
   rewrites `settings.json` itself, so both are `modify_settings.json.tmpl`
   scripts (`home/.chezmoitemplates/vscode/modify-settings.sh`): the repo keys
   from `settings.full.json`, or `settings.minimal.json` when `.minimal` is
   set in `home/.chezmoidata/personal.yaml`, are merged over the live file,
   and keys VS Code or you added are kept. A key removed from the repo stays
   in the live file until you delete it there. `keybindings.json` is still a
   plain template.

2. Extensions themselves are installed by `ops/vscode-extensions.sh` during
   `bash ops/bootstrap.sh --yes`, `bash ops/install.sh`, and
   `mise run sync:apply` when the `code` CLI is available. The script is
   idempotent and skips already-installed extensions.

   You can also run it directly:

   ```bash
   mise run vscode:extensions:dry-run
   mise run vscode:extensions:install
   ```

## Export your current list

```bash
code --list-extensions > /tmp/vscode-extensions.txt
```

## Curated list shipped by automation

`ops/vscode-extensions.sh` installs this list:

```text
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
```

> The list intentionally omits `github.copilot*` because this repo uses
> OpenCode as the AI runtime. Install Copilot separately if you want it.
