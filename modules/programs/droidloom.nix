# Droidloom：在原生 Wayland 窗口中运行 Android 应用
# 依赖已在系统中具备：NVIDIA 专有驱动（modules/nvidia.nix）与 mango 的
# graphical-session.target。
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.programs.droidloom;

  package =
    (pkgs.callPackage "${inputs.droidloom}/package.nix" {
      inherit (cfg) gapps;
    }).overrideAttrs
      (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.python3 ];
        postInstall = ''
          ${old.postInstall or ""}

          # 上游 package.nix 将 /usr/bin/ 批量替换为 $out/bin/，把 /usr/bin/env 误改成了不存在的
          # $out/bin/env，导致 droidloomd.service 的 ExecStartPre (before-start) 无法执行。
          substituteInPlace $out/lib/systemd/system/droidloomd.service \
            --replace-fail "$out/bin/env " "${pkgs.coreutils}/bin/env "

          # Droidloom 的 Android 17 镜像仅构建 64 位用户态，/system/lib 下无 libc.so。
          # 网易易盾等加固壳（如《阴阳师》StubApp / da1vikvn）硬编码读取 /system/lib/libc.so
          # 的 ELF 头（EI_CLASS=ELFCLASS32=1、e_machine=EM_386=3）来识别 x86 宿主；缺失时会误判为
          # arm64 并加载 ARM64 版 libunisec.so 去 GOT-Hook 原生 x86_64 ART 而触发 SIGSEGV。
          # 提供最小合法的 32 位 i386 ELF 共享库桩（保留原有 modules 链接）并映射至 /system/lib，
          # 使加固壳正确识别 x86_64 宿主并加载自带的 assets/libunisec_x86_64.so（ARM64 游戏库仍走 Berberis）。
          mkdir -p $out/lib/droidloom/runtime/compat/lib32
          ln -s /system_dlkm/lib/modules $out/lib/droidloom/runtime/compat/lib32/modules
          ${pkgs.stdenv.cc.bintools.bintools}/bin/as --32 /dev/null -o "$TMPDIR/libc32.o"
          ${pkgs.stdenv.cc.bintools.bintools}/bin/ld -m elf_i386 -shared -soname libc.so \
            "$TMPDIR/libc32.o" -o $out/lib/droidloom/runtime/compat/lib32/libc.so
          chmod 0555 $out/lib/droidloom/runtime/compat/lib32/libc.so

          python3 - "$out/share/droidloom/cell-template.json" "$out/share/droidloom/package.json" <<'PY'
          import json, pathlib, sys

          template_path = pathlib.Path(sys.argv[1])
          package_path = pathlib.Path(sys.argv[2])

          template = json.loads(template_path.read_text())
          override = {
              "source": "/usr/lib/droidloom/current/compat/lib32",
              "target": "/system/lib",
          }
          overrides = template.setdefault("android_file_overrides", [])
          if override not in overrides:
              overrides.append(override)
          template_path.write_text(json.dumps(template, indent=2, sort_keys=True) + "\n")

          pkg = json.loads(package_path.read_text())
          pkg["nixosCompat"] = 1
          package_path.write_text(json.dumps(pkg, indent=2, sort_keys=True) + "\n")
          PY
        '';
      });

  # 本机内核未启用 CONFIG_DMABUF_HEAPS，NVIDIA 需要上游自建的 droidloom_dma_heap 模块。
  # 上游内核模块以 -g 编译，.ko 的调试信息里嵌着 linux-zen-dev 的头文件路径，
  # 会通过 ExecStart 把整棵内核 dev 树（约 3 GB）拉进系统闭包；这里重新构建并剥掉调试信息。
  dmaHeap =
    (config.boot.kernelPackages.callPackage "${inputs.droidloom}/dma-heap.nix" { }).overrideAttrs
      (old: {
        stripDebugList = (old.stripDebugList or [ ]) ++ [ "." ];
      });
in
{
  options.programs.droidloom = {
    enable = lib.mkEnableOption "Droidloom, Android applications in native Wayland windows";
    gapps = lib.mkEnableOption "Google apps, chosen before Android first starts";
  };

  config = lib.mkMerge [
    {
      programs.droidloom = {
        enable = lib.mkDefault true;
        # Google 应用必须在 Android 首次启动前决定；这里不安装 GApps。
        gapps = lib.mkDefault false;
      };
    }

    (lib.mkIf cfg.enable {
      environment.systemPackages = [
        package
        pkgs.android-tools
        pkgs.e2fsprogs
        pkgs.iproute2
        pkgs.iptables
        pkgs.nftables
      ];
      systemd.packages = [ package ];
      services.udev.packages = [ package ];
      security.polkit.enable = true;
      services.pipewire.enable = lib.mkDefault true;

      systemd.mounts = [
        {
          what = "${package}/lib/droidloom";
          where = "/usr/lib/droidloom";
          type = "none";
          options = "bind,ro";
          wantedBy = [ "local-fs.target" ];
          mountConfig.LazyUnmount = true;
        }
      ];

      systemd.tmpfiles.rules = [
        "L+ /usr/share/droidloom - - - - ${package}/share/droidloom"
      ]
      ++ map (name: "L+ /usr/bin/${name} - - - - ${package}/bin/${name}") [
        "droidloom-applications"
        "droidloom-supervisor"
        "droidloom-wayland"
        "droidloomctl"
      ];

      systemd.user.services.droidloom = {
        wantedBy = [ "graphical-session.target" ];
        enableDefaultPath = false;
        restartIfChanged = false;
      };

      systemd.services.droidloomd = {
        path = [ "/run/current-system/sw" ];
        restartIfChanged = false;
      };

      # nixos-rebuild switch 更新 /usr/lib/droidloom 与 /usr/share/droidloom 后，
      # 以 root 同步刷新已存在的 /etc/droidloom/cell.json，避免下次重启 cell 时依赖 pkexec。
      systemd.services.droidloom-refresh-config = {
        description = "Refresh Droidloom cell configuration from updated template";
        wantedBy = [ "multi-user.target" ];
        after = [
          "usr-lib-droidloom.mount"
          "systemd-tmpfiles-setup.service"
          "systemd-tmpfiles-resetup.service"
        ];
        requires = [ "usr-lib-droidloom.mount" ];
        unitConfig.ConditionPathExists = "/etc/droidloom/cell.json";
        restartTriggers = [ package ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${package}/lib/droidloom/droidloom-package-helper before-start";
        };
      };

      systemd.services.droidloom-dma-heap =
        lib.mkIf (lib.elem "nvidia" config.services.xserver.videoDrivers)
          {
            description = "Buffers NVIDIA GPUs share with Android";
            wantedBy = [ "droidloomd.service" ];
            before = [ "droidloomd.service" ];
            unitConfig.ConditionPathExists = "!/dev/dma_heap/system";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${pkgs.kmod}/bin/insmod ${dmaHeap}/droidloom_dma_heap.ko";
            };
          };
    })
  ];
}
