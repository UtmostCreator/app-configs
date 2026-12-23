{ pkgs, ... }:
{
  # The qmd command (home/dot_local/bin/executable_qmd) needs the Vulkan loader on
  # NixOS to reach the GPU. The link keeps the package safe from garbage collection.
  home.file.".local/share/qmd/vulkan-loader".source = pkgs.vulkan-loader;
}
