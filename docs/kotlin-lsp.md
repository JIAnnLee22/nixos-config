# Neovim / Android Kotlin LSP（NixOS）

Kotlin 使用 JetBrains 官方 `kotlin-lsp`，Java 使用 `jdtls`。`dotfile/nvim/lua/android/` 另外负责跳转到 Android SDK 真实源码及 `R.*`、`@resource`、XML widget 等资源位置。详见 [Neovim 开发环境](../dotfile/nvim/README.md)。

## 构建与激活

`home/lsp-servers.nix` 固定 [JetBrains 官方独立发行版 271.2085.0](https://github.com/Kotlin/kotlin-lsp/releases/tag/kotlin-lsp%2Fv271.2085.0) 及其 SHA-256，沿用 NixOS 的自带 JBR 打包。旧版 `263.4421.0` 能正常打印 `--version`，但 LSP 握手前因过期退出；旧版针对 Gradle importer 的类去重补丁未带入新版。

在 `~/nixos-config` 下，先确认所选主机配置及其他工作区改动。以 `dnwx` 为例：

```sh
nix build --no-link .#nixosConfigurations.dnwx.config.system.build.toplevel
sudo nixos-rebuild switch --flake .#dnwx
kotlin-lsp --version
```

也可在不激活系统的情况下只构建并运行 Kotlin LSP：

```sh
lsp=$(nix build --impure --no-link --print-out-paths --expr '
  let f = builtins.getFlake (toString ./.);
  in builtins.head (builtins.filter (p: (p.pname or "") == "kotlin_lsp")
    f.homeConfigurations.jiannlee22.config.home.packages)')
KOTLIN_LSP_CMD="$lsp/bin/kotlin-lsp" \
  nvim --headless -u NONE -l tests/kotlin-lsp-smoke.lua
```

该检查验证实际 LSP 握手、能力和存活；**只通过握手不等于 Android Gradle 导入成功**。指定项目文件的绝对路径 `KOTLIN_LSP_FILE` 以及悬浮位置 `KOTLIN_LSP_HOVER=行:列`（从 1 开始，UTF-16 列号）可进一步验证语义结果。这会触发 Gradle 导入，可能下载依赖、写入构建缓存。

## 排查项目跳转

- `:checkhealth vim.lsp` 检查客户端；`:lua print(vim.lsp.log.get_filename())` 查看日志。若明确报 EAP 过期，更新 `home/lsp-servers.nix` 的版本、URL 和官方校验值，再重新验证握手与实际 Android 项目 `gd`。
- Java 缓冲区用 `:JavaLspInfo` 检查 jdtls 的 Gradle 根和补全能力。jdtls 运行需要 Java 21+；`JAVA_HOME` 也影响 Gradle 导入。是否能解析 Android 项目依赖取决于 Gradle/AGP 的导入结果。
- Android/AGP 导入仍可能因上游版本组合、缺少依赖或 variant 产物失败。可先在项目根构建对应 variant（例如 `./gradlew :app:assembleDebug`），再重启语言服务。
- `:AndroidInfo` 检查 `compileSdk` 与源码目录；`:AndroidSdk android.view.View` 不依赖 Gradle/LSP，可单独验证平台源码。
- 若日志出现 `generateDebugAndroidTestBuildConfig ... before task ... has completed`，是 [LSP-2546](https://youtrack.jetbrains.com/issue/LSP-2546) 的 Android Gradle 导入问题。本机 `~/.gradle/init.d/autotouch-kotlin-lsp.gradle` 仅在 Kotlin LSP 导入指定的 AutoTouch `:app` 时关闭 `androidTest` variant；常规构建、CI 和应用代码不变。上游修复后可移除该本地脚本。
