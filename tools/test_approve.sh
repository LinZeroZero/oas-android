#!/bin/sh
# has_approve 回归用例（WORKFLOW §5 合并三条件①）。
# 为什么要这个文件：2026-12 的 6 例回归把 `gh` 打桩成「直接打印一行文本」，`--jq` 根本没执行，
# 于是只测到末尾的 `case`、测不到 jq 过滤本身——「取全部评论的最后一条」这个 bug 全绿漏过（第 4 轮 🟡#1）。
# 本文件让桩把 JSON 真喂给 jq，测的是 pr.sh 里那段真实表达式。
# 用法：bash tools/test_approve.sh   （缺 jq 则打印 SKIP 并返回 0，不静默假装通过）
set -u

command -v jq >/dev/null 2>&1 || { echo "SKIP: 未安装 jq"; exit 0; }

cd "$(dirname "$0")/.." || exit 1
# 只抽取被测函数本体，不 source 整个 pr.sh（它有 set -euo 与副作用）
eval "$(sed -n '/^LAST_REVIEW=""/p; /^has_approve() {/,/^}/p' tools/pr.sh)"

# gh 桩：解析 `--jq <expr>`，把 $FAKE_JSON 交给真 jq
gh() {
    expr=""
    prev=""
    for a in "$@"; do
        [ "$prev" = "--jq" ] && expr="$a"
        prev="$a"
    done
    printf '%s' "$FAKE_JSON" | jq -r "$expr"
}

fails=0
run() {
    FAKE_JSON="$1"; EXP="$2"; DESC="$3"
    has_approve 1 deadbeef >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$EXP" ]; then
        printf '  ok   %-42s rc=%s\n' "$DESC" "$rc"
    else
        printf '  FAIL %-42s rc=%s 期望 %s\n' "$DESC" "$rc" "$EXP"
        fails=$((fails + 1))
    fi
}

A='{"body":"REVIEW: APPROVE @deadbeef"}'
N='{"body":"REVIEW: APPROVE @deadbeef nits=ok"}'
C='{"body":"收到，谢谢"}'
R='{"body":"REVIEW: REQUEST_CHANGES @deadbeef"}'
O='{"body":"REVIEW: APPROVE @cafebabe"}'
S='{"body":"上轮 REVIEW: APPROVE @deadbeef 已作废"}'
S2='{"body":"REVIEW: APPROVE @deadbeef 已作废"}'
NO='{"body":"我没有写过 REVIEW: APPROVE @deadbeef"}'

run "{\"comments\":[$A]}"   0 '1 首行精确 APPROVE'
run "{\"comments\":[$N]}"   0 '2 APPROVE + nits=ok'
run "{\"comments\":[$S2]}"  1 '3 APPROVE 但同首行写已作废'
run "{\"comments\":[$S]}"   1 '4 否定语义（子串）'
run "{\"comments\":[$NO]}"  1 '5 否定语义（我没写过）'
run '{"comments":[]}'       1 '6 无评论/空'
run "{\"comments\":[$A,$C]}" 0 '7 APPROVE 后有人闲聊（第4轮🟡#1）'
run "{\"comments\":[$C,$A]}" 0 '8 闲聊后再 APPROVE'
run "{\"comments\":[$A,$R]}" 1 '9 APPROVE 后被 REQUEST_CHANGES 撤回'
run "{\"comments\":[$O]}"   1 '10 APPROVE 的是别的 sha'
run "{\"comments\":[$A,$C,$R]}" 1 '11 闲聊+撤回（撤回在最后）'

if [ "$fails" -eq 0 ]; then echo "HARNESS: PASS（11/11）"; exit 0; fi
echo "HARNESS: FAIL（$fails 例）"; exit 1
