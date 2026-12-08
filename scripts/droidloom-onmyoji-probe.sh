#!/usr/bin/env bash
# Droidloom 阴阳师 SIGSEGV 探针：在 libunisec 崩溃瞬间用 gdb 冻结进程，抓 fault 现场。
#
# 目的：判定 fault 页是 host JIT 代码（x86_64，mprotect 可救）还是 guest 代码
#      （arm64，注入也救不了，只能等上游修 translator）。
#
# 用法：sudo bash scripts/droidloom-onmyoji-probe.sh [--fix]
#   --fix  抓到 SIGSEGV 后尝试 mprotect 改成 R|X 再继续，观察是否还能跑
#
# 只读诊断：不改系统、不改 APK、不写 Android 数据。
set -uo pipefail

ADB=/run/current-system/sw/bin/adb
PKG=com.netease.onmyoji
COMP="$PKG/.tag0"
COMM_PREFIX=com.netease.onm # /proc/<pid>/comm 只保留前 15 字节
FIX=0
[ "${1:-}" = "--fix" ] && FIX=1

die() { echo "错误: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "需要 root：sudo bash $0 ${1:-}"
[ -x "$ADB" ] || die "找不到 $ADB"

OWNER=${SUDO_USER:-$(id -un 1000)}
OWNER_UID=$(id -u "$OWNER")
OWNER_GID=$(id -g "$OWNER")
OWNER_HOME=$(getent passwd "$OWNER" | cut -d: -f6)

# adb 必须用桌面用户身份跑，才能连上他自己的 adb server（root 会另起一个）。
as_owner() {
	setpriv --reuid="$OWNER_UID" --regid="$OWNER_GID" --init-groups \
		env HOME="$OWNER_HOME" PATH=/run/current-system/sw/bin:/usr/bin:/bin "$@"
}

GDB=$(nix build --no-link --print-out-paths nixpkgs#gdb 2>/dev/null)/bin/gdb
[ -x "$GDB" ] || die "拿不到 gdb"

as_owner "$ADB" devices -l 2>/dev/null | grep -q "device:droidloom" ||
	die "连不上 droidloom 的 adb（先 droidloomctl start）"
[ "$(as_owner "$ADB" -s device:droidloom shell getprop sys.droidloom.framework_ready 2>/dev/null | tr -d '\r')" = 1 ] ||
	die "Android 未就绪"

find_pid() {
	python3 - "$COMM_PREFIX" <<'PY'
import os, sys, time
prefix = sys.argv[1].encode()
deadline = time.time() + 1.5
while time.time() < deadline:
    for entry in os.scandir('/proc'):
        if not entry.name.isdigit():
            continue
        try:
            with open(f'/proc/{entry.name}/comm', 'rb') as handle:
                comm = handle.read().strip()
        except OSError:
            continue
        if comm.startswith(prefix):
            print(entry.name)
            raise SystemExit
    time.sleep(0.002)
PY
}

write_gdb_script() {
	local pid=$1 out=$2
	cat >"$out" <<EOF
set pagination off
set confirm off
set libthread-db-search-path /nonexistent
handle SIGSEGV stop print nopass
handle SIGBUS stop print nopass
handle SIGILL stop print nopass
continue
printf "==== 冻结于信号 ====\\n"
info registers rip rsp rbp
printf "pc=%p\\n", \$pc
x/6i \$pc
x/16xb \$pc
python
pc = int(gdb.parse_and_eval('\$pc'))
pid = gdb.selected_inferior().pid
print('inferior pid:', pid)
try:
    print('siginfo:', gdb.parse_and_eval('\$_siginfo'))
except Exception as error:
    print('siginfo unavailable:', error)
try:
    for line in open('/proc/%d/maps' % pid):
        lo, hi = (int(field, 16) for field in line.split()[0].split('-'))
        if lo <= pc < hi:
            print('MAP:', line.strip())
            break
    else:
        print('MAP: pc 不在任何映射里')
except Exception as error:
    print('maps error:', error)
end
EOF
	if [ "$FIX" = 1 ]; then
		cat >>"$out" <<'EOF'
printf "==== 尝试 mprotect 该页为 R|X ====\n"
call (int)mprotect((void*)((unsigned long)$pc & ~0xfffUL), 4096, 5)
printf "mprotect 返回后继续，观察是否还能跑 ====\n"
continue
printf "==== 再次停下 ====\n"
x/6i $pc
EOF
	fi
}

RUN=/tmp/droidloom-onmyoji-probe
attempt=0
while [ "$attempt" -lt 3 ]; do
	attempt=$((attempt + 1))
	echo "--- 第 $attempt 次：force-stop 后重新启动 ---"
	as_owner "$ADB" -s device:droidloom shell am force-stop "$PKG" >/dev/null 2>&1
	sleep 0.2
	as_owner "$ADB" -s device:droidloom shell am start -n "$COMP" >/dev/null 2>&1 &
	pid=$(find_pid)
	if [ -z "$pid" ]; then
		echo "没抓到进程（启动或崩溃太快）"
		continue
	fi
	echo "抓到 host pid=$pid，立即 attach"
	write_gdb_script "$pid" "$RUN.gdb"
	timeout 120 "$GDB" -q -batch \
		-iex "set sysroot /proc/$pid/root" \
		-iex "set debuginfod enabled off" \
		-p "$pid" -x "$RUN.gdb" 2>&1 | tee "$RUN.log" | tail -70
	if grep -q "冻结于信号" "$RUN.log"; then
		echo
		echo "=== 现场已保存到 $RUN.log ==="
		exit 0
	fi
done

echo "三次都没能在崩溃前 attach 上；把上面输出发我。"
exit 1
