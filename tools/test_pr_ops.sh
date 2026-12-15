#!/bin/sh
# pr.sh 的「失败必须显形」用例（gate [S4] 会调用）。
#
# 背景（BG-70①）：`cmd_dispatch` 取不到「目的」段时会打印占位符
# `<从 PR 正文「目的」段取一句>` **但返回 0**，占位符与正常结果同貌，最容易被直接粘进送审材料。
# 本文件把它钉死：取不到必须非零退出。
set -u

cd "$(dirname "$0")/.." || exit 1

# 只抽取被测函数，不 source 整个 pr.sh（它有 set -euo 与副作用）
eval "$(sed -n '/^cmd_dispatch() {/,/^}/p' tools/pr.sh)"

have_gh() { return 0; }
fail() { echo "FAIL $1" >&2; exit 1; }

# 桩：按 --json 的字段返回固定 JSON
gh() {
    want=""
    prev=""
    for a in "$@"; do
        [ "$prev" = "--json" ] && want="$a"
        prev="$a"
    done
    case "$want" in
        url) printf '%s\n' 'https://github.com/o/r/pull/1' ;;
        baseRefOid) printf '%s\n' 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' ;;
        headRefOid) printf '%s\n' 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' ;;
        body) printf '%s\n' "$FAKE_BODY" ;;
        *) return 1 ;;
    esac
}

fails=0
run() { FAKE_BODY="$1"; EXP="$2"; DESC="$3"; WANT="${4:-}"
    out=$(cmd_dispatch 1 2>&1); rc=$?
    ok=1
    [ "$rc" = "$EXP" ] || ok=0
    if [ -n "$WANT" ]; then printf '%s' "$out" | grep -qF "$WANT" || ok=0; fi
    if [ "$ok" = "1" ]; then
        printf '  ok   %-40s rc=%s\n' "$DESC" "$rc"
    else
        printf '  FAIL %-40s rc=%s 期望 %s / 含 %s\n' "$DESC" "$rc" "$EXP" "$WANT"
        printf '%s\n' "$out" | sed 's/^/       | /' | head -4
        fails=$((fails + 1))
    fi
}

run '## 目的 / 为什么要改
抓帧与点击要能一键生成。' 0 '新式正文（## 目的）' '目的：抓帧与点击要能一键生成。'
run '**目的**：让接棒会话不必回头问方向。' 0 '老式正文（**目的**：）' '目的：让接棒会话不必回头问方向。'
run '## 改了什么
只有改了什么，没有目的段。' 1 '缺目的段 → 必须非零退出'
run '' 1 '空正文 → 必须非零退出'

if [ "$fails" -eq 0 ]; then echo "PR-OPS: PASS（4/4）"; exit 0; fi
echo "PR-OPS: FAIL（$fails 例）"; exit 1
