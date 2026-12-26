# The ws commands are in the repository multi-repo-setup. Nix puts a fixed version in ~/.local/share.
# To use your own copy, set WS_PROJECTS_DIR to its folder. Without either, this does nothing.
for ws_dir in "${WS_PROJECTS_DIR:-}" "$HOME/.local/share/multi-repo-setup"; do
    if [ -f "$ws_dir/shell/ws.zsh" ]; then source "$ws_dir/shell/ws.zsh"; break; fi
done
unset ws_dir
