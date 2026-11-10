# Android Studio 用户状态迁移
{
  config,
  lib,
  pkgs,
  ...
}:

{
  # 固化 Android SDK 路径：
  # 1. 建立 ~/Android/Sdk -> /etc/android-sdk 的稳定符号链接。
  # 2. 自动迁移 jdk.table.xml 中硬编码的带 hash store path，避免升级后路径断裂和误提示安装。
  home.activation.androidStudioSdkPath = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "${config.home.homeDirectory}/Android"
    if [ -e "/etc/android-sdk" ]; then
      ln -sfn "/etc/android-sdk" "${config.home.homeDirectory}/Android/Sdk"
    fi

    for jdk_table in \
      "${config.home.homeDirectory}"/.config/Google/AndroidStudio*/options/jdk.table.xml; do
      if [ ! -f "$jdk_table" ]; then
        continue
      fi

      ${pkgs.gnused}/bin/sed -i -E \
        's#/nix/store/[a-z0-9]+-androidsdk/libexec/android-sdk#${config.home.homeDirectory}/Android/Sdk#g' \
        "$jdk_table"
    done
  '';

  # 旧配置在系统没有 Secret Service 时会退化为 MEMORY_ONLY，导致 Google/Gemini
  # 等登录令牌在 IDE 退出后立即丢失。只迁移该退化值，保留用户主动选择的
  # KEEPASS 或 DO_NOT_STORE。
  home.activation.androidStudioPasswordSafe = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for security_file in \
      "${config.home.homeDirectory}"/.config/Google/AndroidStudio*/options/security.xml; do
      if [ ! -f "$security_file" ]; then
        continue
      fi

      if ${pkgs.gnugrep}/bin/grep -q 'value="MEMORY_ONLY"' "$security_file"; then
        ${pkgs.gnused}/bin/sed -i 's/value="MEMORY_ONLY"/value="KEYCHAIN"/' "$security_file"
      fi
    done
  '';
}
