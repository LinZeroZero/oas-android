#!/bin/sh
# 门禁自证（BG-77 / BG-78）：对每个 [S] 项构造一个**必然变红**的反例，跑内层 gate 断言它会 FAIL，再还原。
#
# 为什么需要它：`[S3]` 的第一版是 grep 空壳，靠一次**临时**变异测试才证伪（PR #105）；
# 那次操作没落盘，下次改门禁同样可以「看起来对」就合入。这里把「能把它打红」固化下来。
#
# 约定（BG-78，评审 #108 🟡3 之后）：
#   - **不覆盖仓库里的任何既有文件**。要替换 `fetch_vendor` 就用 `OAS_FETCH_VENDOR` 注入 `/tmp` 里的桩；
#     要造失败自测就**新增**一个 `tools/test_zz_selfproof_fail.sh`（残留也是红的，不会变成「假成功」）。
#   - 所有改动可逆（trap 还原），收尾断言 `git status --porcelain tools/` 为空。
#   - 内层 gate 用 OAS_GATE_SELFPROOF=0 避免递归；完整输出只在失败时回显末几行。
set -u

cd "$(dirname "$0")/.." || exit 1

BADFILE="tools/zz-selfproof-bad.sh"                  # [S1] 语法错
FAILTEST="tools/test_zz_selfproof_fail.sh"           # [S4] 必然失败的自测（名字要匹配 tools/test_*.sh）

# 上次自证若被 SIGKILL / CI cancel 打断，会留下这两个文件之一。
# 它们都是「响亮失败」（[S1] 语法红 / [S4] 自测红），不是静默假成功；但直接报错更省排障时间。
for residue in "$BADFILE" "$FAILTEST"; do
    if [ -e "$residue" ]; then
        echo "GATE-SELFPROOF: FAIL（上次自证残留：$residue —— 删掉它再重跑：rm -f $residue）"
        exit 1
    fi
done
TMPD=""

cleanup() {
    rm -f "$BADFILE" "$FAILTEST"
    [ -n "$TMPD" ] && [ -d "$TMPD" ] && rm -rf "$TMPD"
}
trap cleanup EXIT INT TERM HUP

TMPD=$(mktemp -d) || exit 1
VSTUB=""
# 反例的「零残留」判据：跑前跑后 `tools/` 的状态必须**一致**。
# 不能直接断言“工作区干净”——开发时本来就有未提交改动，那会把作者自己的改动静默算成残留（实测踩过）。
BEFORE=$(git status --porcelain tools/ 2>/dev/null)

inner() {
    if [ -n "$VSTUB" ]; then
        OAS_GATE_SELFPROOF=0 OAS_FETCH_VENDOR="$VSTUB" bash tools/gate.sh --static 2>&1
    else
        OAS_GATE_SELFPROOF=0 bash tools/gate.sh --static 2>&1
    fi
}

pass=0
fails=0
ok()  { pass=$((pass + 1));  printf '  ok   %-44s → %s\n' "$2" "$3"; }
ng()  { fails=$((fails + 1)); printf '  FAIL %-44s %s\n' "$2" "$3"; printf '%s\n' "$1" | tail -3 | sed 's/^/       | /'; }

case_fail() { # $1=输出 $2=期望的 FAIL 项名 $3=说明
    if printf '%s' "$1" | grep -q "GATE: FAIL $2"; then
        ok "$1" "$3" "GATE: FAIL $2"
    else
        ng "$1" "$3" "期望 GATE: FAIL $2"
    fi
}

# 桩：只认一个补丁 → 其余变孤儿（[S3] orphan-patch）
mkstub_one() {
    VSTUB="$TMPD/fetch_vendor_one.sh"
    cat > "$VSTUB" <<'STUB'
#!/bin/sh
# selfproof 桩：只认一个补丁，其余变成「孤儿」
echo "[vendor] patch  patches/oas-3.13.patch 已应用"
exit 0
STUB
    chmod +x "$VSTUB"
}

# 桩：认全部补丁，但恰好一个算「已应用」→ 用于断言计数摘要不撒谎
mkstub_count() {
    VSTUB="$TMPD/fetch_vendor_count.sh"
    cat > "$VSTUB" <<'STUB'
#!/bin/sh
# selfproof 桩：全部识别，但只有第一个算已应用 —— 计数摘要必须报 applied 1 / 未应用 N-1
first=1
for p in patches/*.patch; do
    [ -f "$p" ] || continue
    b=$(basename "$p")
    if [ "$first" = "1" ]; then
        echo "[vendor] patch  patches/$b 已应用"
        first=0
    else
        echo "[vendor] patch  patches/$b 未应用"
    fi
done
exit 0
STUB
    chmod +x "$VSTUB"
}

# ---- [S1] 语法：往 tools/ 放一个语法错的脚本 ----
printf 'if then fi\n' > "$BADFILE"
case_fail "$(inner)" shell-syntax '[S1] 语法错脚本'
rm -f "$BADFILE"

# ---- [S3] 孤儿：注入「只认一个补丁」的桩（整文件替换桩，不碰源码字面）----
#      评审 #108 🟡1 的教训：用 sed 改那行循环，等价重构就会变异打空，还把「没打中」报成「门禁没牙」。
mkstub_one
case_fail "$(inner)" orphan-patch '[S3] 补丁失去消费者'
VSTUB=""

# ---- [S3] 计数摘要：断言内层输出里的真实计数（BG-78④，评审 #108 🟡1）----
#      反例形态：把 NAPPLIED 改成恒等于 NPATCH（输出 «applied N / 未应用 0»）时，
#      下面这条字符串断言必然失配 —— 也就是说「门禁自己撒谎」现在也能被打红。
mkstub_count
NP=$(ls patches/*.patch 2>/dev/null | wc -l | tr -d ' ')
if [ "$NP" -lt 2 ]; then
    # 🟢（第 4 轮 #3）：patches/ 只有 0–1 个时，`未应用 $((NP-1))` 会变成 -1 或 0，断言永远不可能命中 → 假红。
    # 这种情况本是仓库坏（BG-75①：空 patches 应 FAIL），此处明说跳过，不冒充通过也不假红。
    printf '  skip %-44s → patches/ 只有 %s 个，无法构造「部分已应用」\n' '[S3] 计数摘要' "$NP"
else
    WANT="applied 1 / 未应用 $((NP - 1))"
    # 🟢（第 4 轮 #5）：HINT 分档同样要有牙——按本机是否真有 vendor 断言对应那句提示。
    if [ -d vendor/oas ]; then HWANT="有 vendor 却未应用＝需排查"; else HWANT="无 vendor（CI）时正常"; fi
    OUT=$(inner)
    VSTUB=""
    if printf '%s' "$OUT" | grep -qF "$WANT" && printf '%s' "$OUT" | grep -qF "$HWANT"; then
        ok "$OUT" '[S3] 计数摘要 + 分档提示' "含「$WANT」与「$HWANT」"
    else
        ng "$OUT" '[S3] 计数摘要 + 分档提示' "缺「$WANT」或「$HWANT」"
    fi
fi

# ---- [S4] 自测：新增一个必然失败的自测脚本（不覆盖既有脚本）----
printf '#!/bin/sh\nexit 1\n' > "$FAILTEST"
case_fail "$(inner)" 'selftest:test_zz_selfproof_fail.sh' '[S4] selftest 失败'
rm -f "$FAILTEST"

# ---- 收尾：反例必须零残留（BG-78①，评审 #108 🟡3 / 第 4 轮 🟢2）----
# 两个反例文件已在 .gitignore 里，所以 `git status` 看不见它们 —— 必须另外用 `[ -e ]` 判存在；
# `git status` 比对只负责「既有被跟踪文件有没有被改动」。
RESIDUE=""
for f in "$BADFILE" "$FAILTEST"; do
    [ -e "$f" ] && RESIDUE="$RESIDUE $f"
done
AFTER=$(git status --porcelain tools/ 2>/dev/null)
if [ -z "$RESIDUE" ] && [ "$BEFORE" = "$AFTER" ]; then
    ok "" '[收尾] tools/ 零残留' '两个反例文件不存在，且跑前跑后状态一致'
else
    ng "$AFTER" '[收尾] tools/ 零残留' "残留:$RESIDUE ／ 状态差异:$AFTER"
fi

TOTAL=$((pass + fails))
if [ "$fails" -eq 0 ]; then
    echo "GATE-SELFPROOF: PASS（$pass/$TOTAL）"
    exit 0
fi
echo "GATE-SELFPROOF: FAIL（$fails/$TOTAL 例）"
exit 1
