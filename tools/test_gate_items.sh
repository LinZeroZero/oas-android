#!/bin/sh
# 门禁自证（BG-77）：对每个 [S] 项构造一个**必然变红**的反例，跑内层 gate 断言它会 FAIL，再还原。
#
# 为什么需要它：`[S3]` 的第一版是 grep 空壳，是靠一次**临时**变异测试才证伪的（PR #105）；
# 那次操作没落盘，下次改门禁同样可以“看起来对”就合入。这里把「能把它打红」固化下来。
#
# 约定：
#   - 所有改动可逆（trap 还原），不在仓库留临时文件；
#   - 内层 gate 用 OAS_GATE_SELFPROOF=0 避免递归；
#   - 每次内层 gate 的完整输出落到 /tmp，失败时回显末几行便于排障。
set -u

cd "$(dirname "$0")/.." || exit 1

BADFILE="tools/zz-selfproof-bad.sh"
FVBAK=""
TPBAK=""

cleanup() {
    rm -f "$BADFILE"
    [ -n "$FVBAK" ] && [ -f "$FVBAK" ] && cp "$FVBAK" tools/fetch_vendor.sh && rm -f "$FVBAK"
    [ -n "$TPBAK" ] && [ -f "$TPBAK" ] && cp "$TPBAK" tools/test_pr_ops.sh && rm -f "$TPBAK"
}
trap cleanup EXIT INT TERM

inner() {
    OAS_GATE_SELFPROOF=0 bash tools/gate.sh --static 2>&1
}

fails=0
check() { # $1=输出 $2=期望的 FAIL 项名 $3=说明
    if printf '%s' "$1" | grep -q "GATE: FAIL $2"; then
        printf '  ok   %-46s → GATE: FAIL %s\n' "$3" "$2"
    else
        printf '  FAIL %-46s 期望 GATE: FAIL %s，实际末行：\n' "$3" "$2"
        printf '%s\n' "$1" | tail -3 | sed 's/^/       | /'
        fails=$((fails + 1))
    fi
}

# ---- [S1] 语法：往 tools/ 放一个语法错的脚本 ----
printf 'if then fi\n' > "$BADFILE"
chmod -x "$BADFILE" 2>/dev/null || true
check "$(inner)" shell-syntax '[S1] 语法错脚本'
rm -f "$BADFILE"

# ---- [S3] 孤儿：把 fetch_vendor 的遍历退回“只认一个补丁” ----
FVBAK=$(mktemp)
cp tools/fetch_vendor.sh "$FVBAK"
sed -i 's#for pf in $(ls -1 "$PATCH_DIR"/\*.patch 2>/dev/null | sort); do#for pf in patches/oas-3.13.patch; do#' tools/fetch_vendor.sh
check "$(inner)" orphan-patch '[S3] 补丁失去消费者'
cp "$FVBAK" tools/fetch_vendor.sh && rm -f "$FVBAK" && FVBAK=""

# ---- [S4] 自测：让一个 selftest 必然失败 ----
TPBAK=$(mktemp)
cp tools/test_pr_ops.sh "$TPBAK"
printf '#!/bin/sh\nexit 1\n' > tools/test_pr_ops.sh
check "$(inner)" 'selftest:test_pr_ops.sh' '[S4] selftest 失败'
cp "$TPBAK" tools/test_pr_ops.sh && rm -f "$TPBAK" && TPBAK=""

if [ "$fails" -eq 0 ]; then echo "GATE-SELFPROOF: PASS（3/3）"; exit 0; fi
echo "GATE-SELFPROOF: FAIL（$fails 例）"; exit 1
