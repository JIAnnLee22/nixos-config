# Fish 使用原生补全、自动建议、语法高亮和 Alt+Backspace 删词，不加载额外插件。
{ ... }:

{
  programs.fish = {
    enable = true;
    # Home Manager automatically loads sessionVariables/sessionPath as native Fish.
    interactiveShellInit = ''
      set -g fish_greeting
    '';
  };
}
