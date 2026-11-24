{ pkgs, ... }:

{
  # Use `y` to launch Yazi and change the shell directory on quit.
  programs.yazi = {
    enable = true;
    enableBashIntegration = true;
    enableFishIntegration = true;
    shellWrapperName = "y";
  };

  # gio / secret-tool are separate outputs and are not put on PATH by services.gvfs.
  home.packages = [
    pkgs.ouch
    pkgs.yaziPlugins.ouch
    pkgs.glib
    pkgs.libsecret
    pkgs.coreutils # bounded commands and private, atomic state writes
  ];

  # 链接 ouch.yazi 插件到 yazi 插件目录
  xdg.configFile."yazi/plugins/ouch.yazi".source = "${pkgs.yaziPlugins.ouch}";

  # Vendor the unmaintained upstream plugin instead of relying on ya pkg updates.
  xdg.configFile."yazi/plugins/gvfs.yazi".source = ./yazi/plugins/gvfs.yazi;
  xdg.configFile."yazi/init.lua".source = ./yazi/init.lua;

  xdg.configFile."yazi/yazi.toml".source = ./yazi/yazi.toml;
  xdg.configFile."yazi/keymap.toml".source = ./yazi/keymap.toml;
  xdg.configFile."yazi/theme.toml".source = ./yazi/theme.toml;
}
