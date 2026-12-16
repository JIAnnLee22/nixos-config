{ config, pkgs, ... }:
let
  dotfile = "${config.home.homeDirectory}/nixos-config/dotfile";
in
{
  programs.neovim = {
    enable = true;
    # Keep the editable dotfile as the only init.lua.
    sideloadInitLua = true;
    withRuby = false;
    withPython3 = false;
    extraPackages = with pkgs; [
      clang-tools
      lua-language-server
      fd
      ripgrep
      jdk21_headless
    ];
    plugins = with pkgs.vimPlugins; [
      blink-cmp
      mini-pick
      (nvim-treesitter.withPlugins (p: with p; [
        c
        cpp
        lua
        kotlin
        java
        xml
        nix
      ]))
    ];
  };

  xdg.configFile."nvim".source = config.lib.file.mkOutOfStoreSymlink "${dotfile}/nvim/";
}
