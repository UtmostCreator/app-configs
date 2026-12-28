# Daily-loop abbreviations, mined from ~27k commands of real shell history
# (git status/add/commit/push loop, php artisan, npm). Abbreviations expand in
# place, so the full command is what lands in history. ~/.zshrc renders its
# aliases from the `abbr -a NAME EXPANSION` lines here, so keep that form: the
# expansion single-quoted or one bare word, no trailing comment. The
# functions gi, nreset, patw, zc and hms are fish-only and have no zsh twin.
# Reference: docs/reference/cli-shortcuts.md

# git (oh-my-zsh git-plugin names; the expansions use the repo's git aliases)
abbr -a gst 'git st'
abbr -a gco 'git co'
abbr -a gl 'git pull'
abbr -a gp 'git push'
abbr -a gd 'git diff'
abbr -a gau 'git add -u'
abbr -a gaa 'git add .'
abbr -a gai 'git add -i'
abbr -a gcmsg 'git commit -m'
# fzf branch pickers (~/.local/bin/git-switch-pick): newest commit nearest the prompt
abbr -a gsw git-switch-pick
abbr -a gswr 'git-switch-pick --remote'
# typo catchers seen in history (exit 127)
abbr -a gti git
abbr -a it git

# PHP / Laravel
abbr -a pa 'php artisan'
abbr -a pat 'php artisan test'
abbr -a punit ./vendor/bin/phpunit
abbr -a pint ./vendor/bin/pint

# Node
abbr -a nr 'npm run'
abbr -a ni 'npm install'

# Listing
abbr -a ll 'eza -lah --git'
abbr -a lt 'eza --tree -L 2'

# lazygit for the stage/diff/commit/push loop (git ui does the same)
abbr -a lg lazygit

# Reload the shell after config edits (replaces `source ~/.zshrc`)
abbr -a reload 'exec fish'

# `gi tst` / `gi tpull`: the space landed one letter late. Move the t back
# when that turns an unknown word into a git command or alias.
function gi --description 'git, fixing the "gi tst" slip'
    set -l a $argv
    if set -q a[1]; and string match -q 't*' -- $a[1]
        set -l known (git --list-cmds=main,others,alias 2>/dev/null)
        set -l rest (string sub -s 2 -- $a[1])
        if not contains -- $a[1] $known; and contains -- $rest $known
            set a[1] $rest
        end
    end
    git $a
end

# Clear the Nuxt/Next build folders, then a clean install. `npm ci` replaces
# node_modules itself, and kept it in a test where the install could not start. It checks
# first, so nothing is deleted when `npm ci` cannot run afterwards.
function nreset --description 'rm .nuxt .next, then npm ci (replaces node_modules)'
    set -l lock
    for f in package-lock.json npm-shrinkwrap.json
        if test -f $f
            set lock $f
            break
        end
    end
    set -l why
    set -l next
    if not test -f package.json
        set why "no package.json in "(pwd)
        set next "required: run nreset in the project folder"
    else if test -z "$lock"
        set -l other
        test -f pnpm-lock.yaml; and set other "pnpm install --frozen-lockfile"
        test -f yarn.lock; and set other "yarn install --frozen-lockfile"
        if test -f bun.lockb; or test -f bun.lock
            set other "bun install --frozen-lockfile"
        end
        if test -n "$other"
            set why "this project uses another package manager, so npm ci cannot run"
            set next "run: $other"
        else
            set why "no package-lock.json here, so npm ci cannot run"
            set next "if this project uses npm, run: npm install (it writes a new lock file and can pick newer versions)"
        end
    else if not command -q npm
        set why "npm is not on PATH"
        set next "required: install Node.js, then run nreset again"
    end
    if test -n "$why"
        echo "FAIL  nreset  $why" >&2
        echo "      $next" >&2
        echo "Nothing was deleted." >&2
        return 1
    end
    set -l dirs
    set -l top $PWD
    while test $top != /; and not test -e $top/.git; and not test -L $top/.git
        set top (path dirname $top)
    end
    for d in .nuxt .next
        if test -e $d; or test -L $d
            set -l tracked
            # A successful query against another index can hide tracked files.
            # A failed query is expected only outside a repository.
            if set -q GIT_DIR; or set -q GIT_INDEX_FILE; or set -q GIT_WORK_TREE; or set -q GIT_COMMON_DIR; or begin
                # The filesystem can resolve a spelling that Git's index does not.
                # Keep the pathspec magic active even in a literal-pathspec environment.
                set tracked (GIT_LITERAL_PATHSPECS=0 git ls-files -- ":(icase)$d" 2>/dev/null)
                test $status -ne 0; and begin
                    test -e $top/.git; or test -L $top/.git
                end
            end
                echo "FAIL  nreset  Git cannot say whether it tracks files in $d" >&2
                echo "      required: repair the repository (see: git status), then run nreset again" >&2
                echo "Nothing was deleted." >&2
                return 1
            end
            if test -n "$tracked"
                echo "nreset: $d stays: Git tracks files in it"
            else
                set -a dirs $d
            end
        end
    end
    if test (count $dirs) -gt 0
        echo "nreset: deleting $dirs, then npm ci replaces node_modules; package.json and $lock stay"
        rm -rf $dirs; or begin
            echo "FAIL  nreset  could not delete $dirs" >&2
            echo "      required: check the folder permissions, then run nreset again" >&2
            return 1
        end
    else
        echo "nreset: npm ci replaces node_modules; package.json and $lock stay"
    end
    npm ci; or begin
        set -l code $status
        echo "FAIL  nreset  npm ci failed (exit $code)" >&2
        if test (count $dirs) -gt 0
            echo "      $dirs deleted already; node_modules may be incomplete; retry: npm ci" >&2
        else
            echo "      node_modules may be incomplete; retry: npm ci" >&2
        end
        return $code
    end
end

# Rerun one focused artisan test whenever a PHP file changes (-r restarts a
# running test, -c clears the screen). Keep it focused: not the whole suite.
function patw --description 'watch PHP files and rerun php artisan test --filter=<name>'
    if not set -q argv[1]
        echo "usage: patw <test filter>" >&2
        return 2
    end
    watchexec -e php -r -c -- php artisan test --filter=$argv[1] $argv[2..]
end

# zc <dir> [agent args...]: jump with zoxide, then start an AI agent there
# (default claude). `z <dir>` followed by an agent was the top Linux pair.
#   zc app-configs        zc api codex --resume
function zc --description 'z <dir>, then start claude (or another agent) there'
    if not set -q argv[1]
        echo "usage: zc <dir> [agent] [args...]" >&2
        return 2
    end
    z $argv[1]; or return
    set -l agent claude
    set -q argv[2]; and set agent $argv[2]
    command $agent $argv[3..]
end

# hms [args]: home-manager switch for this host from the dotfiles flake.
# A bare `home-manager switch` has no config here and fails at once.
function hms --description 'home-manager switch --flake $DOTFILES_DIR/nix#<host>'
    # TODO(niri-trial): pending test and removal, see T-0032.
    if test -e /etc/app-configs/linux-niri
        printf 'FAIL  hms  this computer is updated as one system\n      run: sys-update --apply\n' >&2
        return 2
    end
    set -l dots $DOTFILES_DIR
    test -n "$dots"; or set dots ~/Projects/app-configs
    # --hm-attr: the flake output for this host (wsl on NixOS is wsl-nixos).
    set -l host (bash $dots/ops/detect-host.sh --hm-attr); or return
    # The local install selection (ops/lib/selection.sh) is added through bash,
    # the same way sys-update, sys-install and bootstrap add it; extra args follow.
    bash -c 'f="$1/ops/lib/selection.sh"; [ -f "$f" ] && { . "$f"; selection_args || exit 1; }; exec home-manager switch --flake "$1/nix#$2" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} "${@:3}"' _ $dots $host $argv
end
