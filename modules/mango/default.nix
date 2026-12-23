{ config, pkgs, ... }:
let
  dotfile = "${config.home.homeDirectory}/nixos-config/dotfile";
in
{
  # autostart.conf 的空闲检测（也供独立 Home Manager 使用）；
  # 屏幕电源通过 Mango 自带的 mmsg IPC（dotfile/mango/screen-power.sh）控制。
  home.packages = with pkgs; [
    swayidle
  ];

  xdg.configFile."mango".source = config.lib.file.mkOutOfStoreSymlink "${dotfile}/mango/";
}
