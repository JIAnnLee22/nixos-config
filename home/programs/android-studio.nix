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
  # 3. 自动注入 SDK sourcePath，解决 Android Studio 无法跳转 SDK 内源码的问题。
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

      ${pkgs.python3}/bin/python3 - << 'EOF' "$jdk_table"
import sys, xml.etree.ElementTree as ET

file_path = sys.argv[1]
try:
    tree = ET.parse(file_path)
    root = tree.getroot()
except Exception:
    sys.exit(0)

changed = False
for jdk in root.findall(".//jdk"):
    t = jdk.find("type")
    if t is None or t.get("value") != "Android SDK":
        continue

    additional = jdk.find("additional")
    sdk_target = additional.get("sdk") if additional is not None else None
    if not sdk_target:
        continue

    roots_el = jdk.find("roots")
    if roots_el is None:
        continue

    source_path = roots_el.find("sourcePath")
    if source_path is None:
        source_path = ET.SubElement(roots_el, "sourcePath")

    composite = source_path.find("root[@type=\"composite\"]")
    if composite is None:
        composite = ET.SubElement(source_path, "root", {"type": "composite"})

    target_url = f"file://$USER_HOME$/Android/Sdk/sources/{sdk_target}"
    existing = [r for r in composite.findall("root") if r.get("url") == target_url]
    if not existing:
        ET.SubElement(composite, "root", {"type": "simple", "url": target_url})
        changed = True

if changed:
    tree.write(file_path, encoding="utf-8", xml_declaration=False)
EOF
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
