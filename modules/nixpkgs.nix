# nixpkgs 全局配置
{ ... }:

{
  nixpkgs.config = {
    allowUnfree = true;
    android_sdk.accept_license = true;
    # Android Studio 4.1.3 (legacy) 仍依赖 gtk2；nixpkgs 27.05 已将其标记为 broken。
    # 仅降级该问题为警告，待旧项目迁移后再移除 legacy 包。
    problems.handlers."gtk+".broken = "warn";
  };

}
