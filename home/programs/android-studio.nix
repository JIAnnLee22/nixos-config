# Android Studio 用户状态迁移
{
  config,
  lib,
  pkgs,
  ...
}:

{
  # 固化 Android SDK / JDK 路径：
  # 1. 建立 ~/Android/Sdk -> /etc/android-sdk 的稳定符号链接。
  # 2. 校正 jdk.table.xml 中硬编码的 store path，补齐 Nix 管理的 JDK 11/17/21 条目。
  # 3. 自动注入 Android SDK sourcePath，解决 Android Studio 无法跳转 SDK 内源码的问题。
  home.activation.androidStudioSdkPath = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "${config.home.homeDirectory}/Android"
    if [ -e "/etc/android-sdk" ]; then
      ln -sfn "/etc/android-sdk" "${config.home.homeDirectory}/Android/Sdk"
    fi

    ${pkgs.callPackage ../../packages/android-studio-jdk-table.nix { }}/bin/android-studio-jdk-table-sync || true
  '';

  # 旧配置在系统没有 Secret Service 时会退化为 MEMORY_ONLY，导致 Google/Gemini
  # 等登录令牌在 IDE 退出后立即丢失。只迁移该退化值，保留用户主动选择的
  # KEEPASS 或 DO_NOT_STORE。
  home.activation.androidStudioPasswordSafe = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for security_file in \
      "${config.home.homeDirectory}"/.config/Google/AndroidStudio20[0-9][0-9]*/options/security.xml; do
      if [ ! -f "$security_file" ]; then
        continue
      fi

      if ${pkgs.gnugrep}/bin/grep -q 'value="MEMORY_ONLY"' "$security_file"; then
        ${pkgs.gnused}/bin/sed -i 's/value="MEMORY_ONLY"/value="KEYCHAIN"/' "$security_file"
      fi
    done
  '';
}
