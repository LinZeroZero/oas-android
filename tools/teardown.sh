#!/system/bin/sh
# 收工定序（AGENTS §5）。真机实验结束后跑，缺一不算完。
#
# 用法：
#   sh tools/teardown.sh              # 真执行 + 逐项核账
#   sh tools/teardown.sh --dry-run    # 只打印将要执行的命令（末行 `TEARDOWN: DRY-RUN`，exit 2）
# 末行四态（含前置）：`TEARDOWN: PASS` | `DRY-RUN` | `SKIP <原因>`（exit 3，非设备环境）| `FAIL a,b,c`
#
# 末行三态：`TEARDOWN: PASS` | `TEARDOWN: DRY-RUN` | `TEARDOWN: FAIL a,b,c`（已去重）
#
# 设计约束（每条都是踩过的坑）：
#   1. run() 用 **return** 回传自己的 rc，调用点必须 `X=$(run …); rc=$?`。
#      不能用全局变量：`X=$(run …)` 是子 shell，函数里改全局传不回父 shell。
#   2. pgrep/pkill 模式一律方括号自避（`[l]ogcat`）：su 包装 shell 的 cmdline 会命中自己。
#   3. 不在 su -c 里接管道后取 rc；计数一律把输出拉回本地算。
#   4. 先 `kill -9` daemon、停应用，**最后**才核虚拟屏=0：VD 由 daemon 持有，
#      HANDOFF 收工段的口径就是「杀完再核」（否则常态必假 FAIL）。
#   5. `ls` 无匹配会把错误写 stderr（真机实测 rc=2），所以 ⑧ 用 sentinel 证明 su 通、丢掉 stderr、只数真实匹配。
#   6. 本文件不在 gate ⑨ 扫描面内（⑨ 只扫 README.md 与 docs/*.md），见 docs/BACKLOG.md 的 BG-53。
set -u
APP_PKG="org.onmyoji.oas.android"
GAME_PKG="com.netease.onmyoji"
OPERIT_PKG="com.ai.assistance.operit/.ui.main.MainActivity"
DAEMON_PAT='[a]pp_process.*oas'
LOGCAT_PAT='[l]ogcat -s'
SD_PATTERN="/sdcard/oas_*"
TMP_PATTERN="/data/local/tmp/oas*"   # 必须同时匹配 oas_*.log 与 oas-daemon.log（BG-65）
SENTINEL="__SU_OK__"
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1
DIRECT=0          # 默认走 su；真执行时由前置检查改写
FAILED=""
SKIPPED=""
fail() { case ",$FAILED," in *",$1,"*) ;; *) FAILED="${FAILED:+$FAILED,}$1" ;; esac; }
skip() { SKIPPED="${SKIPPED:+$SKIPPED,}$1"; }
run() {
    local out rc
    if [ "$DIRECT" = "1" ]; then
        out=$(sh -c "$1" 2>&1); rc=$?
    else
        out=$(su -c "$1" 2>&1); rc=$?
    fi
    printf '%s' "$out" | tr -d '\r'
    return $rc
}
say() {
    if [ "$DRY" = "1" ]; then echo "[dry] $1"; return 0; fi
    echo "\$ $1"
    run "$1"; local rc=$?
    [ "$rc" = "0" ] || fail "run-failed:$1"
}
# 前置检查（仅真执行时生效；--dry-run 在任意环境都应可打印）：
# 本仓终端是 Ubuntu proot，su 是 Ubuntu 的 su，am/dumpsys/settings 均不存在。
if [ "$DRY" = "0" ]; then
    if command -v dumpsys >/dev/null 2>&1; then
        DIRECT=1
    elif command -v su >/dev/null 2>&1 && su -c 'command -v dumpsys' >/dev/null 2>&1; then
        DIRECT=0
    else
        echo "TEARDOWN: SKIP not-on-device（无 dumpsys，也拿不到 Android shell）"; exit 3
    fi
fi
echo "== ① 真响铃（人工项）=="
echo "  SKIP ringing-confirm：响铃要人耳确认，脚本只能记账，不当作已核"
skip "ringing-confirm"
echo "== ② 亮屏 =="
say "input keyevent KEYCODE_WAKEUP"
if [ "$DRY" = "0" ]; then
    # 注意：不要把 dumpsys 全量拉进变量再 printf（真机 mksh 实测：135 KB 时 printf 输出为空）。
    # 在设备侧过滤，只带回小结果。
    W=$(run "dumpsys power 2>/dev/null | grep -m1 -o 'mWakefulness=[A-Za-z]*' || true")
    echo "  ${W:-<unknown>}"
    case "${W:-}" in *Awake*) ;; *) fail "not-awake" ;; esac
fi
echo "== ③ Operit 回前台（轮询最多 5 s）=="
say "am start -n $OPERIT_PKG"
if [ "$DRY" = "0" ]; then
    FG=0
    F=""
    for _i in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.5
        F=$(run "dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true")
        case "${F:-}" in *com.ai.assistance.operit*) FG=1; break ;; esac
    done
    echo "  ${F:-<unknown>}"
    [ "$FG" = "1" ] || fail "operit-not-foreground"
fi
echo "== ④ 停 daemon（init 收养，force-stop 杀不掉）=="
if [ "$DRY" = "1" ]; then
    echo "[dry] pgrep -f '$DAEMON_PAT' → kill -9 <pids> → 复核"
else
    D=$(run "pgrep -f '$DAEMON_PAT'"); DRC=$?
    case "$DRC" in
        0)
            echo "  daemon pid=$(printf '%s' "$D" | tr '\n' ',')"
            for p in $D; do say "kill -9 $p"; done
            sleep 1
            D2=$(run "pgrep -f '$DAEMON_PAT'"); D2RC=$?
            case "$D2RC" in 1) ;; *) fail "daemon-still-running" ;; esac
            ;;
        1) echo "  daemon: 无" ;;
        *) fail "run-failed:pgrep-daemon" ;;
    esac
fi
echo "== ⑤ 停应用/游戏 =="
say "am force-stop $APP_PKG"
say "am force-stop $GAME_PKG"
if [ "$DRY" = "0" ]; then
    sleep 1
    P1=$(run "pidof $APP_PKG"); R1=$?
    P2=$(run "pidof $GAME_PKG"); R2=$?
    echo "  app pid='${P1:-none}' game pid='${P2:-none}'"
    case "$R1" in 0) fail "process-still-alive" ;; 1) ;; *) fail "run-failed:pidof-app" ;; esac
    case "$R2" in 0) fail "process-still-alive" ;; 1) ;; *) fail "run-failed:pidof-game" ;; esac
fi
echo "== ⑥ oas 虚拟屏应为 0（放在 kill/force-stop 之后）=="
if [ "$DRY" = "1" ]; then
    echo "[dry] dumpsys window displays → 本地计数 'DisplayInfo{\"oas\"'"
else
    N=$(run "dumpsys window displays 2>/dev/null | grep -c 'DisplayInfo{\"oas\"}' || true")
    case "$N" in ''|*[!0-9]*) fail "run-failed:dumpsys-displays"; N="?" ;; esac
    echo "  oas 屏数=$N"
    [ "$N" = "0" ] || fail "virtual-display-left"
fi
echo "== ⑦ rotation 双项复位 =="
say "settings put system accelerometer_rotation 0"
say "settings put system user_rotation 0"
if [ "$DRY" = "0" ]; then
    A=$(run "settings get system accelerometer_rotation"); ARC=$?
    R=$(run "settings get system user_rotation"); RRC=$?
    echo "  accelerometer_rotation='${A:-<empty>}' user_rotation='${R:-<empty>}'"
    [ "$ARC" = "0" ] || fail "run-failed:get-accelerometer_rotation"
    [ "$RRC" = "0" ] || fail "run-failed:get-user_rotation"
    [ "${A:-}" = "0" ] || fail "autorotate-not-reset"
    [ "${R:-}" = "0" ] || fail "rotation-not-reset"
fi
echo "== ⑧ 清临时文件 =="
say "rm -f $SD_PATTERN"
say "rm -f $TMP_PATTERN"
if [ "$DRY" = "0" ]; then
    # sentinel 证明 su 通；ls 的 stderr（无匹配时真机会报错）闯掉；只数真实匹配。
    L1S=$(run "echo $SENTINEL; ls -d $SD_PATTERN 2>/dev/null")
    case "$L1S" in *"$SENTINEL"*) ;; *) fail "run-failed:ls-sdcard" ;; esac
    L2S=$(run "echo $SENTINEL; ls -d $TMP_PATTERN 2>/dev/null")
    case "$L2S" in *"$SENTINEL"*) ;; *) fail "run-failed:ls-tmp" ;; esac
    L1=$(printf '%s' "$L1S" | grep -v "^$SENTINEL$" | grep -c . || true)
    L2=$(printf '%s' "$L2S" | grep -v "^$SENTINEL$" | grep -c . || true)
    echo "  /sdcard 残留=$L1 /data/local/tmp 残留=$L2"
    [ "$L1" = "0" ] || fail "sdcard-temp-left"
    [ "$L2" = "0" ] || fail "tmp-temp-left"
fi
echo "== ⑨ 杀自起 logcat 进程 =="
if [ "$DRY" = "1" ]; then
    echo "[dry] pgrep -f '$LOGCAT_PAT' → pkill -f '$LOGCAT_PAT' → 复核"
else
    K=$(run "pgrep -f '$LOGCAT_PAT'"); KRC=$?
    case "$KRC" in
        0)
            echo "  logcat pid=$(printf '%s' "$K" | tr '\n' ',')"
            echo "$ pkill -f '$LOGCAT_PAT'"
            run "pkill -f '$LOGCAT_PAT'"; prc=$?
            case "$prc" in 0|1) ;; *) fail "run-failed:pkill-logcat" ;; esac
            sleep 1
            K2=$(run "pgrep -f '$LOGCAT_PAT'"); K2RC=$?
            case "$K2RC" in 1) ;; *) fail "logcat-still-running" ;; esac
            ;;
        1) echo "  logcat 后台进程: 无" ;;
        *) fail "run-failed:pgrep-logcat" ;;
    esac
fi
echo "---"
[ -n "$SKIPPED" ] && echo "SKIP: $SKIPPED"
if [ "$DRY" = "1" ]; then echo "TEARDOWN: DRY-RUN"; exit 2; fi
if [ -n "$FAILED" ]; then echo "TEARDOWN: FAIL $FAILED"; exit 1; fi
echo "TEARDOWN: PASS"
exit 0
