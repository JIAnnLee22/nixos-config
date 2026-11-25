{ config, lib, pkgs, ... }:

let
  dotfile = "${config.home.homeDirectory}/nixos-config/dotfile";
  bashConfig = "${config.xdg.configHome}/bash/interactive.sh";
  # 使用固定的上游版本，不在启动时下载或更新 Oh My Bash。
  ohMyBash = pkgs.fetchzip {
    url = "https://codeload.github.com/ohmybash/oh-my-bash/tar.gz/94c2977eda06f230aafa9628fcd869123f01896b";
    extension = "tar.gz";
    hash = "sha256-czPIoxCRKT8du+2i/SWD8AhRP0wSAfXf+/hlMXWFCXI=";
  };
in
{
  home.shell.enableFishIntegration = false;

  xdg.configFile."bash/interactive.sh".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfile}/bash/interactive.sh";

  programs.bash = {
    enable = true;
    enableCompletion = true;
    # 在 Bash 补全之后、fzf 键绑定之前加载；非登录终端也需要 HM 环境。
    initExtra = lib.mkOrder 150 ''
      if [[ -r "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh" ]]; then
        . "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh"
      fi
      if [[ -r "${bashConfig}" ]]; then
        . "${bashConfig}" "${ohMyBash}"
      fi
    '';
  };

  programs.fzf = {
    enable = true;
    enableBashIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableBashIntegration = true;
  };
}
