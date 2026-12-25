#!/usr/bin/env bash
# For a test whose PATH is one folder of its own with links to the few tools it needs.

# own_rm <folder>: puts an rm there that runs the first rm of the PATH of now, with that PATH.
# A plain link is not enough: the first rm can be a safety check in front of the real one, and
# it looks for the real one on PATH. In that folder it finds only itself.
own_rm() {
    # Never write through a link: that would change the program behind it.
    if [ -L "$1/rm" ]; then echo "own_rm: $1/rm is a link already" >&2; return 1; fi
    printf '#!%s\nPATH=%q exec %q "$@"\n' "$(command -v bash)" "$PATH" "$(command -v rm)" >"$1/rm"
    chmod +x "$1/rm"
}
