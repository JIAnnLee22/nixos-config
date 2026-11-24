# 用户和组配置
{ pkgs, ... }:

{
  programs.fish = {
    enable = true;
    # Translate the system environment at build time, not via Bash on each startup.
    useBabelfish = true;
  };

  # Vial/QMK 键盘配置工具需要的组
  users.groups.plugdev = {};

  users.users.jiannlee22 = {
    isNormalUser = true;
    shell = pkgs.fish;
    extraGroups = [ "wheel" "kvm" "uinput" "plugdev" "disk" ];
  };
}
