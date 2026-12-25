# AGENTS.md — NixOS / Home Manager 配置协作规范

本文件约定 AI 编码代理在本仓库工作时的行为。目标是：**最小、正确、可复现、可验证、可回滚**。

## 1. 基本原则

- **证据优先**：动手前先读 `flake.nix`、目标模块、相关 input 与 `git status`。不确定的 NixOS / Home Manager 选项、包名、模块路径，先用 `nix eval`、`nixos-option`、上游源码或官方选项文档验证，禁止凭记忆写不存在的选项。
- **最小变更**：只改实现需求所必需的模块；不做顺手的全仓格式化、重命名、升级或重构。
- **保留既有 workaround**：带注释的规避方案（硬件、闭包、上游 bug）在未验证前不得删除或“简化”。删除前查引用与提交历史。
- **不编造**：不编造硬件 UUID、设备路径、分区布局、密钥、哈希或版本号；信息缺失时读取现有 `hardware-configuration.nix` 或向用户索取。
- **保护用户改动**：动工前运行 `git status --short`；不得 reset / checkout / stash 用户已有改动；冲突时停下询问。
- **未经明确要求不切换系统**：默认只做 eval / dry-build / build，不执行 `nixos-rebuild switch|boot`、`home-manager switch`、GC 或重启。

## 2. 仓库文件结构

### 2.1 目录职责

```text
.
├── flake.nix                  # 唯一入口：inputs 固定、输出定义、主机/用户装配
├── flake.lock                 # 仅由 nix flake update / nix flake lock 生成
├── hosts/<host>/              # 仅主机专属内容
│   ├── default.nix            # 模块装配清单 + 主机专属 option 值
│   ├── hardware-configuration.nix  # 由 nixos-generate-config 实际生成，禁止手写
│   └── ...                    # 本主机独有的磁盘/网络/设备片段
├── modules/                   # 可复用 NixOS 模块，按领域分组（系统基础/程序/桌面/服务/硬件）
│   ├── programs/<name>.nix
│   ├── desktop/<wm>/
│   └── services/<name>.nix
├── home/                      # Home Manager 用户级模块（<user>.nix 入口 + 按功能分组）
├── packages/                  # 自打包表达式（每包一文件，供 flake packages 暴露）
├── overlays/                  # 包 overlay（纯 final: prev: 函数）
├── profiles/（可选）          # 显式模块分组，仅作为 import 清单
├── tests/、docs/              # 可选验证脚本与流程文档
└── AGENTS.md
```

- 文件名用小写 kebab-case；模块入口用 `default.nix`；一个文件一个主题/职责，明显过长（约超过 200–300 行）时按能力拆分。
- `hosts/<name>/` 只放随硬件/位置变化的内容，不得放通用软件配置；生成后未被 import 的 `configuration.nix` 残留应删除而非保留。
- `modules/` 按领域组织，**不按主机组织**；`home/` 按用户/功能组织，**不按主机组织**。
- `packages/` 每包一个文件，通过 `callPackage` 传参，必须带 `meta`（`description`、`license`，可执行程序加 `mainProgram`）；包里不得引用 `hosts/` 或用户配置。
- `overlays/` 只写 `final: prev:` 纯函数包修改；禁止放 NixOS 模块或业务配置；避免无必要的 `prev` 递归覆盖。
- 共享纯函数/小工具放 `lib/`（如有），不在模块间复制；不要重复实现 nixpkgs 已有 helper。
- 路径引用一律用相对路径（`./...`、`../...`），不写绝对路径。
- 禁止提交 `result`、`result-*`、`.direnv/`、构建产物、日志、明文密钥；应更新 `.gitignore`。
- 不为了“整洁”移动/重命名现有文件，除非已检查全部引用并得到用户确认。

### 2.2 命名与可读性

- 变量/函数 camelCase；自定义 option 使用点分命名空间（如 `modules.<feature>.<name>`），布尔开关统一命名为 `enable`。
- 文件开头或非显然配置块前注释用途；flake 输出与主机装配清单用注释分组。
- 命名表达意图（`androidStudioJdkTableSync` 优于 `x`）；避免无意义缩写。

## 3. 多主机与任意组装（重点）

仓库按**模块积木 + 每主机装配清单**组织：一台主机 = 一组可复用模块 + 极少量专属差异。任何主机都应能按需增删模块，而不波及其他主机的求值与构建。

### 3.1 分层与依赖规则

- 同一配置不得在多个主机复制粘贴；第二次出现就应抽成模块或 profile，用 option 参数化差异。
- **依赖方向单向**：`hosts/` 可以引用 `modules/`、`home/`、`packages/`；`modules/`、`home/` **禁止**引用 `hosts/**`，也禁止在共享模块中出现具体主机名、用户名、家目录、设备 UUID 或路径；这些必须通过 option 或 `specialArgs` 传入。
- 禁止在共享模块里用 `config.networking.hostName`、主机名或机器特征做分支判断（隐式耦合）；主机差异只能出现在该主机的装配清单或显式 option 值里。
- 禁止“魔法自动发现”（如 `builtins.readDir` 扫描目录自动 import）；模块清单保持显式、扁平、可 grep 追踪。
- profile 只是显式 `imports` 分组；避免多层嵌套 import 链导致难以判断某主机实际启用了什么。

### 3.2 能力开关与可组合性

- 每个可能被不同主机组合/关闭的能力都必须有明确 option（仓库自有 `modules.<x>.enable` 或复用 nixpkgs `programs.<x>.enable`），带 `type`、`default`、`description`；未开启该 option 的主机求值结果不得改变。
- **模块自包含**：启用模块 A 所需的 imports、服务、用户组、环境变量、包由 A 自己声明，或通过依赖 option 显式声明；不得要求使用方再手工改模块 B 才能工作。
- 跨模块/跨层只消费公开 option（如 `osConfig.programs.<x>.enable`），不得假定另一模块已启用并直接引用其内部产物；不确定时用 `lib.optional`/`mkIf` 防御式读取。
- **NixOS ↔ Home Manager**：HM 侧读取系统状态只限显式 option / `osConfig`。独立 HM（`osConfig = null` 或未提供）必须有 fallback 或显式参数，禁止无条件解引用 `osConfig`。
- 互斥能力（桌面二选一、显示管理器、内核、代理栈等）必须显式建模：用同一 option 的 enum，或用 `assertions` 报错指明冲突；禁止静默覆盖。切换实现只改装配清单，不改模块内部。
- 高副作用模块（自定义服务、开放端口、自动登录、驱动、全局代理、桌面会话）应独立成模块，由主机装配决定是否引入，不得藏进基础模块。
- 每个主机入口必须能独立 eval / build；新增模块必须接入对应 flake 输出。

### 3.3 新增或调整主机的流程

1. `hosts/<name>/` 只放实际生成的 `hardware-configuration.nix` 与主机专属差异；入口 `default.nix` 维护显式的模块装配清单。
2. 在 `flake.nix` 注册 `nixosConfigurations.<name>`（或 HM 用户入口），显式列出模块清单与 `specialArgs`；`stateVersion` 由每主机/每用户自行固定，不随升级改动。
3. 需要现有主机的某项能力时，优先复用/抽取已有模块，而不是复制文件；需要新能力时先按 3.2 定义 option，再接到装配清单。
4. 删除/停用主机上的模块前确认无其他主机依赖；文件仍有引用则保留，不留半删除状态。
5. 修改后对受影响主机逐一验证；汇报影响矩阵（主机 × 模块）。

### 3.4 多主机反模式（禁止）

- 复制粘贴主机配置，或用 `if hostName == ...` / `config.networking.hostName` 做分支
- 共享模块硬编码用户名、家目录、主机名、设备路径或 UUID
- 隐式依赖另一个模块已启用，直接使用其产物
- 自动扫描目录 import、靠目录名或主机名魔法
- 修改共享模块/input/overlay 后只验证一台主机
- option 缺少 `default`，或改变默认值却不说明对其他主机的影响
- 用注释掉模块引用来当“开关”（开关必须是 option 或装配清单中的显式取舍）

## 4. 代码与模块规范

### 4.1 格式与语言风格

- 格式：`nixfmt-rfc-style`（若仓库配置），2 空格缩进；保持文件现有风格，不做无关重排。
- 模块参数用 `{ config, lib, pkgs, inputs, ... }:`（按需省略未用项）；不用 `with pkgs;` 大范围引入，避免遮蔽。
- 文件结构：顶部 `let` 放局部常量/生成文件，随后 `{ imports = [...]; options = {...}; config = lib.mkIf ... { ... }; }`；`imports` 显式列出并按类别分组。
- 优先级：`lib.mkIf` 控制启用；`lib.mkDefault` 给默认值；`lib.mkForce` 仅在确有模块冲突时使用，并注释冲突来源。
- 优先声明式：优先使用 nixpkgs 模块选项与包，而不是 `systemd.services.*.script` 里的命令式安装、直接写 `/etc` 或 `environment.etc` 兜底；仅在上游无选项时才写包装脚本或 service。
- 命令引用用 `lib.getExe pkg` 或 `"${pkg}/bin/name"`；脚本用 `pkgs.writeShellApplication`（带 `runtimeInputs`）或 `writeText` 生成到 store，不手工散写 `/bin/bash` 路径或临时文件。
- 条件列表用 `lib.optional`/`lib.optionals`，条件属性用 `lib.optionalAttrs`/`lib.mapAttrs`；不要手写 `//` 与 `if` 拼接大量属性。
- 可复现性：新增下载必须固定版本/rev 与 `hash`；禁止 `import <nixpkgs>`、`builtins.getFlake` 取未锁输入、无 hash 的 `fetchTarball`、`--impure`、本地绝对路径与硬编码 `/nix/store/...`。
- 避免 `rec { }` 意外自引用；不对大 attrset 做无谓深求值。
- 注释只写**为什么**、非显然约束与上游链接，不写复述代码的注释。

### 4.2 模块模板

```nix
{ config, lib, pkgs, ... }:
let
  cfg = config.modules.example;
in
{
  options.modules.example = {
    enable = lib.mkEnableOption "Example module";
    # 其他可调项：lib.mkOption { type = ...; default = ...; description = "..."; }
  };

  config = lib.mkIf cfg.enable {
    # 只声明启用本模块所需的配置，保持自包含
    environment.systemPackages = [ pkgs.example ];
  };
}
```

- 自定义 option 必须提供 `type` 与 `description`；可调项给安全 `default`；优先复用 nixpkgs 已有 option，不重复包装同名 option。
- `config` 主体用 `lib.mkIf` 包裹，避免未启用时仍产生配置或求值副作用。
- 复杂模块把辅助函数放在 `let` 或独立子文件，保持入口可读。

### 4.3 包、overlay 与脚本

- 自打包用 `callPackage` 风格，参数显式；优先用 `finalAttrs`（或仓库既有风格）；固定 `src` 版本与 `hash`。
- 修改上游包优先 `overrideAttrs`/overlay 并注释原因；不要无理由 fork nixpkgs 包。
- 不写未参数化的全局 `import ./foo.nix {}`；flake inputs 通过 `specialArgs` 显式传入。
- 脚本逻辑避免复制到多处；一段逻辑只在一个模块或共享 helper 中定义。

### 4.4 可维护性

- 每个模块只承担一个明确目标；出现第二处复用/差异时再抽象为 option 或 helper，不为了抽象而抽象。
- 非显然 workaround 必须注释原因（上游 issue 链接、现象、适用版本），并集中在一处处理。
- 新增/修改代码与相邻风格（命名、缩进、注释语言）保持一致。

## 5. 依赖、input 与版本

- `flake.lock` 只能由 `nix flake update` / `nix flake lock` 更新，**禁止手改** lock 或伪造 rev/hash。
- input 固定到发布 tag 或明确 rev；网络受限时用明确 URL（如 `git+https://...?shallow=1&ref=...`）并注释原因，避免依赖易限流的 shorthand。
- 升级 input 必须单独成步：读上游 changelog / breaking changes → 更新 → 受影响主机逐一 dry-build → 汇报差异；不得混入功能改动。
- `follows nixpkgs` 的取舍：纯配置/开发工具可跟随主 nixpkgs；携带独立运行时闭包的包（FHS、Wine、原生运行时等）按需保留自有 nixpkgs，改 follows 前必须验证运行时闭包。
- 不引入新的 channel 或未固定来源的 import。

## 6. 密钥与隐私

- 禁止在仓库、提交或回复中写入明文密码、token、私钥；沿用仓库既有 secret 机制（如 sops-nix / agenix / 运行时 secret 文件）。
- 不读取、打印或展开 secret 文件；不把 auth、会话、缓存或使用数据纳入配置。
- 修改用户目录配置前确认作用域：系统级 vs 用户级 vs 临时目录。

## 7. 验证与完成定义

按顺序执行可执行的检查，并汇报**实际命令与结果**：

1. `git diff --check`（空白与冲突标记）
2. 格式检查（`nixfmt --check`，若仓库提供）
3. `nix flake check --no-build`（若环境允许）
4. 求值检查：`nix eval .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`（或 `.name`）
5. 构建检查：`nixos-rebuild dry-build --flake .#<host>`、`home-manager build --flake .#<user>`；无法构建时明确写“未验证”及原因，不得声称通过
6. 多主机验证：改动共享模块（`modules/`、`home/`、`packages/`、overlay 或 flake input）时，必须对所有引用它的主机/用户逐一 eval 或 dry-build；未覆盖的主机必须在回复中列出
7. 组合性检查：新增/修改 option 时确认默认值不改变现有主机，并分别验证开启与关闭该 option 均可求值；互斥组合应触发断言或在编译前报错
8. `git diff` 逐块复核，确认未意外影响其他主机/用户；运行相关既有测试

- 除非用户明确要求，不新增测试文件；相关既有测试必须运行。
- 构建失败先定位最小根因（读 error trace、必要时 `--show-trace`、检查选项类型与 merge 冲突），不得用 `mkForce`、关闭检查、`--impure` 或放宽 sandbox 掩盖。
- 执行 switch/boot 前说明影响的主机/用户与回滚方式（上一代 boot entry / `home-manager generations`），且必须经用户明确要求。

## 8. 需用户确认的高风险操作

以下操作不得自行执行，须用户明确确认：

- `nixos-rebuild switch|boot`、`home-manager switch`、重启/关机/登出
- 修改引导器、内核参数、分区、文件系统、LUKS、swap、休眠配置
- 修改用户列表、密码、sudoers、SSH 主机密钥、防火墙放开公网端口
- 启用/禁用整个桌面环境或网络栈
- `nix-collect-garbage -d`、删除 generations、删除疑似无用的旧文件/模块（先查引用）
- 修改全局 Nix 设置：`trusted-users`、`experimental-features`、`sandbox`

## 9. 沟通与交付格式

- 默认中文；结论先行，再给依据。
- 交付顺序：**结果** → **改动**（`path:line` + 原因）→ **验证**（实际命令与结果；未运行说明原因）→ **风险/待办**（含未验证项）。
- 多文件/多主机变更列出影响矩阵（主机 × 模块）。
- 明确区分已验证事实、推断与未知；未知项不得写得像已验证。
- 不粘贴大段未变配置，引用 `path:line`。

## 10. 禁止清单（速查）

- 不凭记忆编造 option / 包名 / 模块路径
- 不手改 `flake.lock`、不伪造 hash 或 rev
- 不硬编码密钥、`/nix/store` 路径、硬件 UUID
- 不随意使用 `--impure`、`sandbox false`、全局放宽 `allowUnfree`/`allowBroken`
- 不用 `nix-env -i` 做命令式安装
- 不删除 workaround 与解释性注释
- 不自动升级 input、不顺手全仓格式化/重构
- 不执行未经确认的 switch/boot/GC/删除
- 不伪造构建或测试结果
- 不做复制粘贴式跨主机配置或按主机名分支
- 不在共享模块中硬编码主机/用户/设备信息
- 不制造隐式模块耦合或自动扫描 import
- 不修改共享模块后只验证单台主机
- 不提交 `result`、`.direnv/`、构建产物、日志或明文密钥
- 不无必要地移动/重命名现有文件
- 不在共享模块使用 `with pkgs;` 遮蔽或硬编码绝对/临时路径
