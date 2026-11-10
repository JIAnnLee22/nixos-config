# 本地 gvfs.yazi

基于已停止维护的 `boydaihungst/gvfs.yazi`，保留上游挂载、卸载、跳转、连接管理及按目录重连功能。来源、固定提交和许可见 [UPSTREAM.md](UPSTREAM.md) 与 [LICENSE](LICENSE)。当前配置针对 Yazi 26.9.1。

## 部署与使用

`home/yazi.nix` 通过 Home Manager 链接整个插件目录和 `home/yazi/init.lua`，并安装提供 `gio` 的 GLib、提供 `secret-tool` 的 libsecret 及 coreutils。不需要也不要执行 `ya pkg add .../gvfs`，否则会与声明式部署冲突。

```sh
home-manager switch --flake ~/nixos-config#jiannlee22
```

新文件尚未被 Git 跟踪时，先执行 `git add home/yazi/init.lua home/yazi/plugins/gvfs.yazi`（Nix Git flake 默认忽略未跟踪文件），再运行上述切换命令。重启 Yazi 后使用：

| 快捷键（依次按） | 功能 |
| --- | --- |
| `M a` | 添加连接：输入 URI、SMB 域（通常为 `WORKGROUP`）、显示名称 |
| `M m` | 选择未挂载连接，认证、挂载后跳转；若均已挂载则跳转到已有连接 |
| `g m` | 选择并跳转到已挂载设备，包括 PCManFM 已挂载的共享 |
| `M u` | 普通卸载，不强制中断文件操作 |
| `M e` / `M r` | 编辑 / 删除已保存连接；已挂载时先普通卸载，失败则中止 |
| `M R` | 重连当前目录所在设备，保留原路径 |
| 连按两次反引号 | 在挂载前的位置与共享目录间切换 |

URI 示例：`smb://user@192.168.1.10/share`、`smb://WORKGROUP;user@nas/share`。密码只在挂载时的隐藏输入框输入；禁止 `user:password@host`（包括编码后的冒号）。中文共享名称可以直接输入，也可以使用百分号编码。不要把实际账号、服务器或连接列表写入 Nix 配置 / Git。

默认只列出网络共享和非 `file` 设备，隐藏本地系统分区。若需要管理本地磁盘，在 `home/yazi/init.lua` 移除对应的 `blacklist_devices` 项。没有配置强制卸载、弹出设备或全局自动挂载快捷键。

## 系统条件

- Linux 桌面用户 D-Bus 会话、`services.gvfs.enable = true`，GVFS 启用 Samba 后端与 FUSE。
- 本仓库 `dnwx`、`ser` 已导入 `modules/services/smb.nix`；仅切换 Home Manager **不会**为其他系统或尚未应用配置的系统启用 GVFS。需要时执行对应主机的 `sudo nixos-rebuild switch --flake ~/nixos-config#主机名`。
- `modules/security.nix` 已启用 GNOME Keyring。保存密码前仍会询问；钥匙环不可用时允许手动输入，不把密码降级保存到文件。
- SSH/headless 会话必须自行提供可用的用户 D-Bus / GVFS / FUSE 环境；不自动修改系统或启动另一套 keyring daemon。

排障：`gio mount -li` 查看设备；`gio info 'smb://服务器/共享'` 查看挂载后的 `local path`。FUSE 路径通常在 `/run/user/$(id -u)/gvfs/`；若缺少 `local path`，先修复 GVFS/FUSE 会话。直接终端挂载可用 `gio mount 'smb://user@服务器/共享'`。排障输出可能包含私有服务器信息，分享前请脱敏。

## 本地修复与行为

- 密码经管道 stdin 传给 `gio` / `secret-tool` / `pass`，不进入 shell 字符串、进程参数或连接文件；拒绝认证输入中的 NUL、CR、LF。正确 flush Yazi 的缓冲 stdin 后才关闭管道。
- 固定 `LC_ALL=C` 解析 GIO 输出；移除 `which`、`[` 与主要的 shell/grep 管道依赖。外部命令通常限时 30 秒（终止宽限 2 秒），非认证错误不重复挂载，失效的已保存密码会重新提示输入。
- 修复缺少 `local path` / `uri` 时对 nil 调用 `gsub`、无卷的 UUID 元数据、空悬停项、空设备列表、黑名单重复删除及多挂载点只卸载第一个等问题。
- 中文 URI 与百分号编码按同一连接比较，避免重复列出已挂载共享；URI 前缀匹配要求目录边界，避免混淆 `share` / `share2`。断线重连保留缓存 URI、丢弃过期挂载状态，SFTP 子目录跳转解码路径中的空格等字符。
- 连接与自动挂载记录默认保存在 `${XDG_STATE_HOME:-~/.local/state}/yazi/`，文件分别为 `gvfs.private`、`gvfs_automounts.private`。通过 0600 临时文件与原子 rename 保存，保留 SMB 域；仅保存手动添加的连接。旧配置目录下的同名记录只在新文件不存在时读取，下一次保存写入新位置，不删除旧文件。
- 状态仍采用上游的十六进制字符串 JSON 格式，**不是加密**，不应包含密码。损坏 / 无法读取的状态会通知而不是阻止 Yazi 启动，并禁止覆盖该文件；先备份移走或修复文件，再重启 Yazi。写入失败会恢复内存中的原连接列表，不报告虚假的保存成功。
- `home/yazi/yazi.toml` 对 `/run/user/*/gvfs/**` 禁用 MIME 内容探测、预加载及预览，避免浏览即下载远程文件；远程目录预览也禁用。正常浏览、复制、移动不受此限制。按 MIME 选择的打开规则可能不再命中，可用 `O` 手动选择打开器。
- 修复原有 `[[plugin.prepend_previewers]]` 表作用域导致 `previewers` 落在错误层级的问题，本地文件仍保留 ouch 归档预览。
- 凭据使用独立的版本 2 命名空间：Keyring 始终精确匹配共享路径、端口和域（空值也显式匹配），避免查找 / 删除一个连接时误命中其他共享；`pass` 路径组件经过转义，删除操作不再递归删除目录。上游版本 1 的旧密码保留、不自动迁移，需要重新输入并确认保存。
- 上游 `jump-to-device --automount` 仍是显式可选操作：会触发系统中所有已加载的 automount 单元，默认快捷键不调用。辅助脚本通过 `sh` 读取 Nix store 文件，不再尝试 chmod 只读源；触发访问有超时，不列出整个目录。

GOA（Google Drive / OneDrive）、MTP、`pass` 与自动重连扩展分支保留自上游，未配置账号的功能需要各自的系统后端；不代表已在本机逐一验证。升级 Yazi 时应重新核对 Lua API。
