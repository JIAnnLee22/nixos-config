# 在 Android Studio 读取/写入 jdk.table.xml 前后校正 JDK 与 Android SDK 路径。
# - Android SDK 指向稳定的 ~/Android/Sdk，避免 Nix store hash 变化导致路径断裂；
# - Nix 管理的 JDK（11/17/21）固定指向 ~/.jdks/openjdk-*，并补齐缺失条目与 jrt 模块根。
{
  pkgs,
  ...
}:

let
  jdkReleases = {
    "11" = "${pkgs.jdk11.home}/release";
    "17" = "${pkgs.jdk17.home}/release";
    "21" = "${pkgs.jdk21.home}/release";
  };
in
pkgs.writeShellScriptBin "android-studio-jdk-table-sync" ''
  set -u
  export HOME="''${HOME:-/home/$(id -un)}"
  shopt -s nullglob

  for jdk_table in "$HOME"/.config/Google/AndroidStudio20[0-9][0-9]*/options/jdk.table.xml; do
    [ -f "$jdk_table" ] || continue
    ${pkgs.python3}/bin/python3 - "$jdk_table" <<'PYEOF'
import os
import re
import sys
import xml.etree.ElementTree as ET

file_path = sys.argv[1]
home = os.environ["HOME"]
releases = {
    "11": "${jdkReleases."11"}",
    "17": "${jdkReleases."17"}",
    "21": "${jdkReleases."21"}",
}

try:
    with open(file_path, encoding="utf-8") as f:
        raw = f.read()
except Exception:
    sys.exit(0)

sdk_replacement = home + "/Android/Sdk"
raw_new = re.sub(
    r"/nix/store/[a-z0-9]+-androidsdk/libexec/android-sdk",
    sdk_replacement,
    raw,
)
changed = raw_new != raw

try:
    root = ET.fromstring(raw_new)
except Exception:
    sys.exit(0)

component = root.find("./component[@name='ProjectJdkTable']")
if component is None:
    sys.exit(0)


def parse_release(path):
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except Exception:
        return None
    version_match = re.search(r'JAVA_VERSION="([^"]+)"', text)
    modules_match = re.search(r'MODULES="([^"]*)"', text)
    if not version_match or not modules_match:
        return None
    parts = version_match.group(1).split(".")
    version = "Java " + ".".join(parts[:3])
    modules = modules_match.group(1).split()
    if not modules:
        return None
    return version, modules


def normalized_url(url):
    return url.replace("$USER_HOME$", home)


def matches_canonical(jdk, name, version, modules):
    name_el = jdk.find("name")
    type_el = jdk.find("type")
    version_el = jdk.find("version")
    home_el = jdk.find("homePath")
    if name_el is None or name_el.get("value") != name:
        return False
    if type_el is None or type_el.get("value") != "JavaSDK":
        return False
    if version_el is None or version_el.get("value") != version:
        return False
    expected_home = "$USER_HOME$/.jdks/openjdk-" + name
    if home_el is None or home_el.get("value") != expected_home:
        return False

    ann_urls = [
        r.get("url")
        for r in jdk.findall("./roots/annotationsPath/root/root")
        if r.get("url")
    ]
    if [normalized_url(u) for u in ann_urls] != [
        "$APPLICATION_HOME_DIR$/plugins/java/lib/resources/jdkAnnotations.jar!/"
    ]:
        return False

    expected_cp = {
        normalized_url("jrt://" + expected_home + "!/" + mod) for mod in modules
    }
    actual_cp = {
        normalized_url(r.get("url"))
        for r in jdk.findall("./roots/classPath/root/root")
        if r.get("url")
    }
    if actual_cp != expected_cp:
        return False

    expected_sp = {
        normalized_url("jar://" + expected_home + "/lib/src.zip!/" + mod)
        for mod in modules
    }
    actual_sp = {
        normalized_url(r.get("url"))
        for r in jdk.findall("./roots/sourcePath/root/root")
        if r.get("url")
    }
    return actual_sp == expected_sp


def build_jdk(name, version, modules):
    jdk = ET.Element("jdk", {"version": "2"})
    ET.SubElement(jdk, "name", {"value": name})
    ET.SubElement(jdk, "type", {"value": "JavaSDK"})
    ET.SubElement(jdk, "version", {"value": version})
    home_url = "$USER_HOME$/.jdks/openjdk-" + name
    ET.SubElement(jdk, "homePath", {"value": home_url})
    roots = ET.SubElement(jdk, "roots")

    annotations_path = ET.SubElement(roots, "annotationsPath")
    ann_composite = ET.SubElement(annotations_path, "root", {"type": "composite"})
    ET.SubElement(
        ann_composite,
        "root",
        {
            "url": "jar://$APPLICATION_HOME_DIR$/plugins/java/lib/resources/jdkAnnotations.jar!/",
            "type": "simple",
        },
    )

    class_path = ET.SubElement(roots, "classPath")
    cp_composite = ET.SubElement(class_path, "root", {"type": "composite"})
    for module in modules:
        ET.SubElement(
            cp_composite,
            "root",
            {"url": "jrt://" + home_url + "!/" + module, "type": "simple"},
        )

    javadoc_path = ET.SubElement(roots, "javadocPath")
    ET.SubElement(javadoc_path, "root", {"type": "composite"})

    source_path = ET.SubElement(roots, "sourcePath")
    sp_composite = ET.SubElement(source_path, "root", {"type": "composite"})
    for module in modules:
        ET.SubElement(
            sp_composite,
            "root",
            {
                "url": "jar://" + home_url + "/lib/src.zip!/" + module,
                "type": "simple",
            },
        )
    return jdk


# 固定 Nix 管理的 JDK 条目，避免 JDK 升级后反序列化旧 store 路径导致类型解析失败。
for name, release_path in releases.items():
    parsed = parse_release(release_path)
    if parsed is None:
        continue
    version, modules = parsed
    target = None
    for jdk in component.findall("jdk"):
        name_el = jdk.find("name")
        type_el = jdk.find("type")
        if (
            name_el is not None
            and name_el.get("value") == name
            and type_el is not None
            and type_el.get("value") == "JavaSDK"
        ):
            target = jdk
            break
    if target is not None and matches_canonical(target, name, version, modules):
        continue
    canonical = build_jdk(name, version, modules)
    if target is not None:
        index = list(component).index(target)
        component.remove(target)
        component.insert(index, canonical)
    else:
        component.append(canonical)
    changed = True


# 为 Android SDK 条目注入源码根，解决无法跳转 SDK 源码的问题。
for jdk in component.findall("jdk"):
    type_el = jdk.find("type")
    if type_el is None or type_el.get("value") != "Android SDK":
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

    target_url = "file://$USER_HOME$/Android/Sdk/sources/" + sdk_target
    existing = {
        normalized_url(r.get("url"))
        for r in composite.findall("root")
        if r.get("url")
    }
    if normalized_url(target_url) not in existing:
        ET.SubElement(
            composite,
            "root",
            {"url": target_url, "type": "simple"},
        )
        changed = True

if changed:
    tree = ET.ElementTree(root)
    try:
        ET.indent(tree, space="  ")
    except AttributeError:
        pass
    tmp_path = file_path + ".tmp"
    tree.write(tmp_path, encoding="utf-8", xml_declaration=True)
    os.replace(tmp_path, file_path)
PYEOF
  done
''
