{
  description = "NixOS flake for jiannlee22";
  inputs = {
    # `github:` uses api.github.com and hits anonymous rate limits on shared IPs (VPN/proxy).
    nixpkgs.url = "git+https://github.com/NixOS/nixpkgs.git?shallow=1&ref=nixos-unstable";
    # master = unstable line; matches nixos-unstable (avoids github: API on flake update).
    home-manager = {
      url = "git+https://github.com/nix-community/home-manager.git?shallow=1&ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mango = {
      url = "git+https://github.com/mangowm/mango.git?shallow=1&ref=refs/tags/0.19.19";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dwm = {
      url = "git+ssh://git@github.com/JIAnnLee22/dwm.git?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mangobar = {
      url = "git+https://github.com/mangowm/mangobar.git?shallow=1&ref=refs/tags/0.2.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    kotlin_lsp = {
      url = "git+https://github.com/JIAnnLee22/kotlin_lsp.flake.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # 独立仓库的 tag 会被 root flake.lock 固定，避免配置中到处查版本。
    wechat = {
      url = "git+ssh://git@github.com/JIAnnLee22/wechat-nix.git?ref=refs/tags/v4.1.13.29";
      # 不 follows root nixpkgs：Release closure 必须对应 wechat-nix 自己锁定的 nixpkgs。
    };
    qq = {
      url = "git+ssh://git@github.com/JIAnnLee22/qq-nix.git?ref=refs/tags/v3.2.35-54395";
      # 保留 qq-nix 自己锁定的 nixpkgs，以使用已验证的 FHS runtime closure。
    };
    onmyoji = {
      url = "git+https://github.com/JIAnnLee22/onmyoji.flake.git";
      # 保留 onmyoji 锁定的 nixpkgs，确保 Wine 与游戏运行环境闭包一致。
    };
    pi = {
      url = "git+https://github.com/earendil-works/pi.git?shallow=1&ref=refs/tags/v1.11.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # 正式 tag v0.1.0-69 不含 Nix 打包文件，固定到 nixos 分支中对应的发布提交。
    # 模块内的 callPackage 使用本仓库的 pkgs，避免 lock 里多锁一份 nixpkgs。
    droidloom = {
      url = "git+https://github.com/denialwm/droidloom.git?shallow=1&ref=nixos&rev=43daa57ef19274af6378f6997f84e4bc79dc7db6";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      home-manager,
      mango,
      mangobar,
      kotlin_lsp,
      ...
    }:
    let
      system = "x86_64-linux";
      overlays = import ./modules/overlays { inherit inputs; };
      pkgs = import nixpkgs {
        inherit system overlays;
      };
    in
    {
      packages.${system}.kotlin-toolchain = pkgs.callPackage ./packages/kotlin-toolchain.nix { };

      # Standalone: `home-manager switch --flake ~/nixos-config#jiannlee22`
      # (`-c` is --specialisation, not a config path.)
      homeConfigurations.jiannlee22 = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = {
          inherit inputs;
          # imports 的条件不能依赖 _module.args；独立 HM 没有 NixOS osConfig。
          osConfig = null;
        };
        modules = [
          ./home/jiannlee22.nix
          {
            home.packages = [
              home-manager.packages.${system}.home-manager
            ];
          }
        ];
      };

      nixosConfigurations.dnwx = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs home-manager; };
        modules = [
          # Overlays
          { nixpkgs.overlays = overlays; }

          # 主机配置（包括硬件和主机特定网络）
          ./host/dnwx

          # kotlin_lsp is installed by the Home Manager LSP module below.

          # nixpkgs 全局配置
          ./modules/nixpkgs.nix

          # Nix 设置
          ./modules/nix-settings.nix

          # 系统基础
          ./modules/boot.nix
          ./modules/locale.nix
          ./modules/networking.nix
          ./modules/hardware.nix

          # 字体
          ./modules/fonts.nix

          # 安全
          ./modules/security.nix

          # 程序
          ./modules/programs/java.nix
          ./modules/programs/cli.nix
          ./modules/programs/development.nix
          ./modules/programs/gui.nix
          ./modules/programs/nix-ld.nix
          ./modules/programs/clash.nix
          ./modules/programs/foot.nix
          ./modules/programs/droidloom.nix

          # 硬件服务
          ./modules/audio.nix
          ./modules/bluetooth.nix

          ./modules/programs/fcitx5.nix

          # 桌面环境：mango.nix / dwm.nix 二选一，只需替换下一条桌面引用。
          ./modules/desktop/common.nix
          ./modules/desktop/mango.nix

          # 系统服务
          ./modules/services/envfs.nix
          ./modules/services/ssh.nix
          ./modules/services/smb.nix

          # Home Manager
          home-manager.nixosModules.default
          ./modules/home-manager.nix

          # 用户
          ./modules/users.nix
        ];
      };

      nixosConfigurations.ser = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs home-manager; };
        modules = [
          # Overlays
          { nixpkgs.overlays = overlays; }

          # 主机配置（包括硬件和主机特定网络）
          ./host/ser

          # kotlin_lsp is installed by the Home Manager LSP module below.

          # nixpkgs 全局配置
          ./modules/nixpkgs.nix

          # Nix 设置
          ./modules/nix-settings.nix

          # 系统基础
          ./modules/boot.nix
          ./modules/locale.nix
          ./modules/networking.nix
          ./modules/hardware.nix

          # 字体
          ./modules/fonts.nix

          # 安全
          ./modules/security.nix

          # 程序
          ./modules/programs/java.nix
          ./modules/programs/cli.nix
          ./modules/programs/development.nix
          ./modules/programs/gui.nix
          ./modules/programs/nix-ld.nix
          ./modules/programs/clash.nix

          # 硬件服务
          ./modules/audio.nix
          ./modules/bluetooth.nix

          ./modules/programs/fcitx5.nix
          ./modules/programs/remote-controller.nix

          # 桌面环境：mango.nix / dwm.nix 二选一，只需替换下一条桌面引用。
          ./modules/desktop/common.nix
          ./modules/desktop/mango.nix

          # 系统服务
          ./modules/services/envfs.nix
          ./modules/services/ssh.nix
          ./modules/services/smb.nix

          # Home Manager
          home-manager.nixosModules.default
          ./modules/home-manager.nix

          # 用户
          ./modules/users.nix
        ];
      };

      nixosConfigurations.qemu = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs home-manager; };
        modules = [
          ./host/qemu
          ./modules/nix-settings.nix
          ./modules/locale.nix
          ./modules/networking.nix
          home-manager.nixosModules.default
          ./modules/home-manager.nix
          ./modules/users.nix
          ./modules/desktop/xfce
          ./modules/programs/clash.nix
        ];
      };
    };
}
