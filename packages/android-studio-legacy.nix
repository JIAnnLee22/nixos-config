# Android Studio 4.1.3 (build 201.7199119)
# 用于打开仍使用 Android Gradle Plugin 4.1.3 / Gradle 6.5 的旧项目。
# 与当前 Android Studio 2026.x 并存；配置目录自动使用 AndroidStudio4.1，不与新版本冲突。
{
  pkgs,
  sdkRoot ? "/home/jiannlee22/Android/Sdk",
}:

let
  version = "4.1.3.0";
  pname = "android-studio-4.1.3";
  fontsConf = pkgs.makeFontsConf { fontDirectories = [ ]; };
  vmOptions = pkgs.writeText "android-studio-4.1.3.vmoptions" ''
    -Ddisable.android.first.run=true
    # 默认 1280m 堆偏小，固定 12G 堆以降低 GC 频率。
    -Xms12g
    -Xmx12g
  '';
  # 显式固定 4.1.3 的配置/缓存目录，与 2026.x 完全隔离。
  ideaProperties = pkgs.writeText "android-studio-4.1.3-idea.properties" ''
    idea.config.path=''${user.home}/.config/Google/AndroidStudio4.1
    idea.system.path=''${user.home}/.cache/Google/AndroidStudio4.1
    idea.plugins.path=''${user.home}/.local/share/Google/AndroidStudio4.1
    idea.log.path=''${user.home}/.cache/Google/AndroidStudio4.1/log
  '';

  androidStudio = pkgs.stdenv.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://edgedl.me.gvt1.com/edgedl/android/studio/ide-zips/4.1.3.0/android-studio-ide-201.7199119-linux.tar.gz";
      hash = "sha256-9Zl0nKR82gbTkuJ2QBfIqKDHuWOmqI7UlLQyvs58vBs=";
    };
    nativeBuildInputs = [
      pkgs.unzip
      pkgs.makeWrapper
    ];
    dontPatchShebangs = true;
    installPhase = ''
      cp -r . $out
      wrapProgram $out/bin/studio.sh \
        --set-default JAVA_HOME "$out/jre" \
        --set ANDROID_HOME "${sdkRoot}" \
        --set ANDROID_SDK_ROOT "${sdkRoot}" \
        --set QT_QPA_PLATFORM xcb \
        --set GDK_BACKEND x11 \
        --set STUDIO_PROPERTIES "${ideaProperties}" \
        --set ANDROID_EMULATOR_USE_SYSTEM_LIBS 1 \
        --set QT_XKB_CONFIG_ROOT "${pkgs.xkeyboard_config}/share/X11/xkb" \
        --set FONTCONFIG_FILE ${fontsConf} \
        --prefix PATH : "${
          pkgs.lib.makeBinPath [
            pkgs.coreutils
            pkgs.findutils
            pkgs.gnugrep
            pkgs.which
            pkgs.gnused
            pkgs.file
            pkgs.mesa-demos
            pkgs.pciutils
            pkgs.setxkbmap
            pkgs.gnutar
            pkgs.gzip
            pkgs.git
            pkgs.procps
          ]
        }" \
        --prefix LD_LIBRARY_PATH : "${
          pkgs.lib.makeLibraryPath [
            pkgs.fontconfig
            pkgs.freetype
            pkgs.libxext
            pkgs.libxi
            pkgs.libxrender
            pkgs.libxtst
            pkgs.libsecret
            (pkgs.lib.getLib pkgs.stdenv.cc.cc)
            pkgs.pkgsi686Linux.stdenv.cc.cc.lib
            pkgs.zlib
            pkgs.pkgsi686Linux.zlib
            pkgs.libxrandr
            pkgs.alsa-lib
            pkgs.dbus
            pkgs.expat
            pkgs.libbsd
            pkgs.libpulseaudio
            pkgs.libuuid
            pkgs.libx11
            pkgs.libxcb
            pkgs.libxcomposite
            pkgs.libxcursor
            pkgs.libxdamage
            pkgs.libxfixes
            pkgs.libGL
            pkgs.nspr
            pkgs.nss_latest
            pkgs.systemdLibs
            pkgs.gtk2
            pkgs.glib
          ]
        }"

      lldb_bin="$(find "$out" -name LLDBFrontend | head -n 1)"
      if [ -n "$lldb_bin" ]; then
        wrapProgram "$lldb_bin" --prefix LD_LIBRARY_PATH : "${
          pkgs.lib.makeLibraryPath [
            pkgs.ncurses5
            pkgs.zlib
          ]
        }"
      fi
    '';
  };

  fhsEnv = pkgs.buildFHSEnv {
    pname = "${pname}-fhs-env";
    inherit version;
    multiPkgs = pkgs: [
      pkgs.ncurses5
      (pkgs.runCommand "fedoracert" { } ''
        mkdir -p $out/etc/pki/tls/
        ln -s ${pkgs.cacert}/etc/ssl/certs $out/etc/pki/tls/certs
      '')
    ];
    # buildFHSEnv 默认只透传 /etc/static，不会透传自定义 /etc/android-sdk；
    # 补齐后 ~/Android/Sdk 在 FHS 内才能解析到真实 SDK。
    extraBwrapArgs = [
      "--symlink /etc/static/android-sdk /etc/android-sdk"
    ];
  };

  desktopItem = pkgs.makeDesktopItem {
    name = pname;
    exec = pname;
    icon = pname;
    desktopName = "Android Studio 4.1.3";
    comment = "Android Studio 4.1.3 (AGP 4.1.x)";
    categories = [
      "Development"
      "IDE"
    ];
    startupNotify = true;
    startupWMClass = "jetbrains-studio";
  };
in
pkgs.runCommand pname
  {
    inherit version;
    preferLocalBuild = true;
    allowSubstitutes = false;
    passthru = {
      inherit androidStudio;
      fhsEnv = fhsEnv;
    };
    meta = {
      description = "Android Studio 4.1.3 IDE for AGP 4.1.x legacy projects";
      homepage = "https://developer.android.com/studio/archive";
      license = with pkgs.lib.licenses; [
        asl20
        unfree
      ];
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  }
  ''
    mkdir -p $out/{bin,share/pixmaps}
    cat > $out/bin/${pname} <<'EOF'
    #!${pkgs.runtimeShell}
    export ANDROID_HOME="${sdkRoot}"
    export ANDROID_SDK_ROOT="$ANDROID_HOME"
    # 4.1.3 使用的旧 JBR/GTK 对 Wayland 支持不完整，强制走 X11（XWayland）。
    export QT_QPA_PLATFORM=xcb
    export GDK_BACKEND=x11
    export STUDIO_VM_OPTIONS="${vmOptions}"
    config_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/Google/AndroidStudio4.1"
    # 首次启动时阻止 Android Studio 4.1 自动导入 2026.x 的配置（否则会带入不兼容的字体/插件状态）。
    if [ ! -e "$config_dir/options/other.xml" ]; then
      mkdir -p "$config_dir"
      : > "$config_dir/migrate.config"
    fi
    exec ${pkgs.lib.getExe fhsEnv} ${androidStudio}/bin/studio.sh "$@"
    EOF
    chmod +x $out/bin/${pname}
    ln -s ${androidStudio}/bin/studio.png $out/share/pixmaps/${pname}.png
    ln -s ${desktopItem}/share/applications $out/share/applications
  ''
