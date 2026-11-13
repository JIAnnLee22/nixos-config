{ config, pkgs, ... }:
let
  dotfile = "${config.home.homeDirectory}/nixos-config/dotfile";
in
{
  # autostart.conf 的空闲检测与屏幕电源控制（也供独立 Home Manager 使用）。
  home.packages = with pkgs; [
    swayidle
    wlopm
  ];

  xdg.configFile."mango".source = config.lib.file.mkOutOfStoreSymlink "${dotfile}/mango/";
}
