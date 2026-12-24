# GUI 应用程序
{
  config,
  pkgs,
  inputs,
  ...
}:

let
  baseRepo = builtins.fromJSON (builtins.readFile "${inputs.nixpkgs}/pkgs/development/mobile/androidenv/repo.json");
  aosp17SystemImage = {
    archives = [
      {
        arch = "all";
        os = "all";
        sha1 = "8842a57a6b146423debb46c1496a9c0986aa1b9e";
        size = 907680404;
        url = "https://dl.google.com/android/repository/sys-img/android/x86_64-37.0_r06.zip";
      }
    ];
    displayName = "Intel x86_64 Atom System Image";
    last-available-day = 20676;
    license = "android-sdk-license";
    name = "system-image-37.0-default-x86_64";
    path = "system-images/android-37.0/default/x86_64";
    revision = "37.0-default-x86_64";
    revision-details = {
      "major:0" = "6";
    };
    type-details = {
      "abi:4" = "x86_64";
      "api-level:0" = "37.0";
      "base-extension:2" = "true";
      "element-attributes" = {
        "xsi:type" = "ns12:sysImgDetailsType";
      };
      "extension-level:1" = "22";
      "tag:3" = {
        "display:1" = "Default Android System Image";
        "id:0" = "default";
      };
    };
  };
  googlePlay17SystemImage = {
    archives = [
      {
        arch = "all";
        os = "all";
        sha1 = "7ba53fe131fad2cfc3de2b88e32fde5c529fc9c7";
        size = 2233472201;
        url = "https://dl.google.com/android/repository/sys-img/google_apis_playstore/x86_64-37.0_r08.zip";
      }
    ];
    displayName = "Google Play Intel x86_64 Atom System Image";
    last-available-day = 20676;
    license = "android-sdk-license";
    name = "system-image-37.0-google_apis_playstore-x86_64";
    path = "system-images/android-37.0/google_apis_playstore/x86_64";
    revision = "37.0-google_apis_playstore-x86_64";
    revision-details = {
      "major:0" = "8";
    };
    type-details = {
      "abi:4" = "x86_64";
      "api-level:0" = "37.0";
      "base-extension:2" = "true";
      "element-attributes" = {
        "xsi:type" = "ns12:sysImgDetailsType";
      };
      "extension-level:1" = "22";
      "tag:3" = {
        "display:1" = "Google Play";
        "id:0" = "google_apis_playstore";
      };
      "vendor:2" = {
        "display:1" = "Google Inc.";
        "id:0" = "google";
      };
    };
  };
  androidRepo = baseRepo // {
    images = {
      "37.0" = {
        default.x86_64 = aosp17SystemImage;
        google_apis_playstore.x86_64 = googlePlay17SystemImage;
      };
      "37" = {
        default.x86_64 = aosp17SystemImage;
        google_apis_playstore.x86_64 = googlePlay17SystemImage;
      };
    };
  };

  androidSdk = pkgs.androidenv.composeAndroidPackages {
    repo = androidRepo;
    # 22.0 内含 Google Android CLI（android），与其他工具共用同一套 SDK。
    cmdLineToolsVersion = "22.0";
    # Android 开发所需的平台 SDK 与 AOSP 17 模拟器镜像。
    platformVersions = [
      "33"
      "34"
      "35"
      "36"
      "36.1"
      "37"
    ];
    buildToolsVersions = [
      "30.0.3"
      "34.0.0"
      "35.0.0"
      "36.0.0"
      "37.0.0"
    ];
    includeEmulator = true;
    includeSystemImages = true;
    systemImageTypes = [
      "default"
      "google_apis_playstore"
    ];
    abiVersions = [ "x86_64" ];
    includeSources = true;
    # 保留默认 NDK，同时为旧项目提供 r21b。
    includeNDK = true;
    ndkVersions = [
      "latest"
      "21.1.6352462"
    ];
    includeCmake = true;
  };
  androidSdkRoot = "${androidSdk.androidsdk}/libexec/android-sdk";
  # 固定 IDE 的稳定版，不为此更新整套 nixpkgs；上游追平后直接使用其软件包。
  androidStudioVersion = "2026.2.3.7"; # Rabbit 3 Patch 1
  androidStudioPackage =
    if pkgs.lib.versionOlder pkgs.android-studio.version androidStudioVersion then
      pkgs.callPackage (import "${inputs.nixpkgs}/pkgs/applications/editors/android-studio/linux.nix" {
        inherit (pkgs.android-studio) meta pname;
        channel = "stable";
        version = androidStudioVersion;
        sources.x86_64-linux = {
          url = "https://edgedl.me.gvt1.com/edgedl/android/studio/ide-zips/${androidStudioVersion}/android-studio-rabbit3-patch1-linux.tar.gz";
          sha256Hash = "sha256-8vdmfmEibgVQ1B8zgs09pod0RkuZFG1dqi50S/2pytk=";
        };
      }) {
        fontsConf = pkgs.makeFontsConf { fontDirectories = [ ]; };
        tiling_wm = false;
      }
    else
      pkgs.android-studio;
  androidStudioWithSdk =
    (androidStudioPackage.override {
      # buildFHSEnv 默认只透传 /etc/static，不会透传自定义 /etc/android-sdk。
      # 补齐稳定路径，否则 ~/Android/Sdk 在 IDE 及其模拟器进程中是断链。
      buildFHSEnv =
        args:
        pkgs.buildFHSEnv (
          args
          // {
            extraBwrapArgs = (args.extraBwrapArgs or [ ]) ++ [
              "--symlink /etc/static/android-sdk /etc/android-sdk"
            ];
          }
        );
    }).withSdk androidSdk.androidsdk;
  androidStudioVmOptions = pkgs.writeText "android-studio.vmoptions" ''
    # SDK 由 Nix 完整提供；禁止首次启动向导再次尝试下载并写入只读的 Nix Store。
    -Ddisable.android.first.run=true
    # 默认 2G 堆在大型项目中频繁 GC，导致 CPU 负载飙升；
    # 固定 12G 堆，避免堆扩缩容与 GC 抖动，同时为 Gradle 与模拟器留出内存。
    -Xms12g
    -Xmx12g
  '';
  # 显式固定 2026.x 的配置/缓存目录，与 4.1.3 完全隔离。
  androidStudioIdeaProperties = pkgs.writeText "android-studio-idea.properties" ''
    idea.config.path=''${user.home}/.config/Google/AndroidStudio2026.2.3
    idea.system.path=''${user.home}/.cache/Google/AndroidStudio2026.2.3
    idea.plugins.path=''${user.home}/.local/share/Google/AndroidStudio2026.2.3
    idea.log.path=''${user.home}/.cache/Google/AndroidStudio2026.2.3/log
  '';
  androidStudioJdkTableSync = pkgs.callPackage ../../packages/android-studio-jdk-table.nix { };
  androidStudioLegacy = import ../../packages/android-studio-legacy.nix {
    inherit pkgs;
    sdkRoot = "/home/jiannlee22/Android/Sdk";
  };
  androidStudio = pkgs.symlinkJoin {
    name = "android-studio-with-sdk-${androidStudioPackage.version}";
    paths = [ androidStudioWithSdk ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      # 启动前校正 jdk.table.xml：覆盖上次 IDE 退出时写回旧 store 路径的情况。
      # 模拟器内置 Qt 仅带 xcb 等后端，不支持桌面全局指定的 wayland。
      # 只覆盖 IDE 及其子进程，避免模拟器因找不到平台插件而 SIGABRT。
      wrapProgram "$out/bin/android-studio" \
        --run "${androidStudioJdkTableSync}/bin/android-studio-jdk-table-sync || true" \
        --set STUDIO_VM_OPTIONS ${androidStudioVmOptions} \
        --set STUDIO_PROPERTIES ${androidStudioIdeaProperties} \
        --set QT_QPA_PLATFORM xcb
    '';
  };

  aosp17Emulator = pkgs.writeShellScriptBin "aosp17-emulator" ''
    export ANDROID_HOME="${androidSdkRoot}"
    export ANDROID_SDK_ROOT="${androidSdkRoot}"
    # 与 IDE 启动路径保持一致，不继承桌面强制的 Wayland Qt 后端。
    export QT_QPA_PLATFORM=xcb
    if ! "${androidSdk.emulator}/bin/emulator" -list-avds 2>/dev/null | grep -q "^aosp_17$"; then
      echo "AVD 'aosp_17' not found. Creating virtual device with AOSP 17 (API 37.0)..."
      "${androidSdk.androidsdk}/bin/avdmanager" create avd \
        -n aosp_17 \
        -k "system-images;android-37.0;default;x86_64" \
        -d "pixel_9" \
        --force
      if [ -f "$HOME/.android/avd/aosp_17.avd/config.ini" ]; then
        sed -i 's/hw.gpu.enabled=no/hw.gpu.enabled=yes/' "$HOME/.android/avd/aosp_17.avd/config.ini"
        sed -i 's/hw.ramSize=2G/hw.ramSize=4096M/' "$HOME/.android/avd/aosp_17.avd/config.ini"
      fi
    fi
    exec "${androidSdk.emulator}/bin/emulator" -avd aosp_17 "$@"
  '';

  googlePlay17Emulator = pkgs.writeShellScriptBin "googleplay17-emulator" ''
    export ANDROID_HOME="${androidSdkRoot}"
    export ANDROID_SDK_ROOT="${androidSdkRoot}"
    # 与 IDE 启动路径保持一致，不继承桌面强制的 Wayland Qt 后端。
    export QT_QPA_PLATFORM=xcb
    if ! "${androidSdk.emulator}/bin/emulator" -list-avds 2>/dev/null | grep -q "^google_play_17$"; then
      echo "AVD 'google_play_17' not found. Creating virtual device with Google Play Android 17 (API 37.0)..."
      "${androidSdk.androidsdk}/bin/avdmanager" create avd \
        -n google_play_17 \
        -k "system-images;android-37.0;google_apis_playstore;x86_64" \
        -d "pixel_9" \
        --force
      if [ -f "$HOME/.android/avd/google_play_17.avd/config.ini" ]; then
        sed -i 's/hw.gpu.enabled=no/hw.gpu.enabled=yes/' "$HOME/.android/avd/google_play_17.avd/config.ini"
        sed -i 's/hw.ramSize=2G/hw.ramSize=4096M/' "$HOME/.android/avd/google_play_17.avd/config.ini"
      fi
    fi
    exec "${androidSdk.emulator}/bin/emulator" -avd google_play_17 "$@"
  '';

  feishu = pkgs.feishu;
  feishuWayland = pkgs.symlinkJoin {
    name = "${feishu.name}-wayland-ime";
    paths = [ feishu ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/opt/bytedance/feishu/bytedance-feishu" \
        --add-flags "--ozone-platform=wayland" \
        --add-flags "--enable-wayland-ime" \
        --add-flags "--wayland-text-input-version=3"

      # 上游 desktop 使用绝对 store 路径，必须改为包装后的启动器。
      rm "$out/share/applications/bytedance-feishu.desktop"
      substitute "${feishu}/share/applications/bytedance-feishu.desktop" \
        "$out/share/applications/bytedance-feishu.desktop" \
        --replace-fail \
          "Exec=${feishu}/opt/bytedance/feishu/bytedance-feishu %U" \
          "Exec=$out/opt/bytedance/feishu/bytedance-feishu %U"
    '';
  };
in
{
  # 固化系统级标准路径，使外部工具与 IDE 永远能访问当前世代最新的完整 SDK。
  environment.etc."android-sdk".source = androidSdkRoot;

  # 让 Gradle、Neovim、Android Studio 等统一使用规范的稳定用户路径。
  environment.sessionVariables = {
    ANDROID_HOME = "/home/jiannlee22/Android/Sdk";
    ANDROID_SDK_ROOT = "/home/jiannlee22/Android/Sdk";
  };

  environment.systemPackages = with pkgs; [
    google-chrome
    inputs.qq.packages.${pkgs.stdenv.hostPlatform.system}.default
    (if config.programs.mango.enable or false then feishuWayland else feishu)
    mpv
    pcmanfm
    freerdp
    remmina
    qemu_kvm
    # 图形化 askpass 程序
    x11_ssh_askpass
    vial
    androidStudio
    # Android Studio 4.1.3：供仍使用 AGP 4.1.3 / Gradle 6.5 的旧项目使用。
    androidStudioLegacy
    # 暴露 android、adb、fastboot、avdmanager 等 SDK 工具与 Android 模拟器。
    androidSdk.androidsdk
    androidSdk.emulator
    aosp17Emulator
    googlePlay17Emulator
    scrcpy
    kitty
    motrix
    zenity
    flameshot
    telegram-desktop
  ];
}
