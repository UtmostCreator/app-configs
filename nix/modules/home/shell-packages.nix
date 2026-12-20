{ pkgs, ... }:
{
  # Zsh plugin packages. Sourced from ~/.zshrc, which chezmoi renders from
  # home/dot_zshrc.tmpl. The host provides the shell executable.
  home.packages = with pkgs; [
    zsh-autosuggestions
    zsh-syntax-highlighting
  ];
}
