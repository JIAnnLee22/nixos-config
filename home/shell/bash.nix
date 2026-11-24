# Bash 仅作为脚本、开发环境和工具的后备 Shell，不加载交互增强插件。
{ config, ... }:

{
  programs.bash = {
    enable = true;
    enableCompletion = true;
    # Non-login Bash still needs the shared Home Manager environment.
    # profileDirectory works for both NixOS and standalone Home Manager.
    initExtra = ''
      if [[ -r "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh" ]]; then
        . "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh"
      fi
    '';
  };
}
