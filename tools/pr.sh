#!/usr/bin/env bash
# PR 操作封装（gh 优先，缺则回落 urllib）。末行固定 `PR: OK <cmd>` / `PR: DRY-RUN` / `PR: FAIL <原因>`。
#
# 用法：
#   bash tools/pr.sh status <n>
#   bash tools/pr.sh create --head <branch> [--title T] [--body-file F] [--base main]
#   bash tools/pr.sh ready <n>
#   bash tools/pr.sh merge <n> --expect-head <sha> --signoff "<用户签发原话，可含空格>"
#   bash tools/pr.sh cleanup
#   任意写操作可加 --dry-run：只打印将执行的 gh/git 命令，**并且跳过 CI 校验**（不联网）
#
# 闸门（都是判据，不是口令）：
#   1. ready / merge 先查 CI：任何非 SUCCESS/NEUTRAL/SKIPPED 的 check 即拒。
#   2. merge 必须给 --expect-head，且与当前 headRefOid **逐字相等**：
#      否则拒——审的是旧 sha、却合当下 head，是“审的≠合的”。
#   3. merge 必须给 --signoff "原话"（不能只给 flag）：原话写进 squash 提交 body，事后可查“谁签的”。
#   4. merge 后用 `gh pr view --json state` 复核 = MERGED 才算成；删分支失败降级为提示。
#   5. 所有取数（checks / ls-remote）都判 rc：取不到写 `fetch-failed`，不把“没取到”当“没事”。
#   token 经 `git credential fill` 现读，不回显、不落盘、不进 argv。
set -u

FAILED=""
DRYRUN=0
fail() { [ -z "$FAILED" ] && FAILED="$1"; }

need_git() {
    git rev-parse --git-dir >/dev/null 2>&1 || { echo "PR: FAIL 不在 git 仓库内"; exit 1; }
}

load_token() {
    # 用 git 自己的凭据接口解析（兼容 https://u:t@host 与 credential-store 两种格式）
    TOKEN=$(printf 'protocol=https\nhost=github.com\n\n' | git credential fill 2>/dev/null | sed -n 's/^password=//p' | tr -d '\r\n')
    [ -n "${TOKEN:-}" ] && export GH_TOKEN="$TOKEN"
}

have_gh() { command -v gh >/dev/null 2>&1 && [ -n "${GH_TOKEN:-}" ]; }

repo_slug() {
    url=$(git config --get remote.origin.url 2>/dev/null)
    printf '%s' "$url" | sed -E 's#.*github\.com[:/]##; s#\.git$##'
}

# 只打印不执行（--dry-run）
act() {
    if [ "$DRYRUN" = "1" ]; then echo "[dry] $*"; return 0; fi
    "$@"
}

# CI 闸：非绿即拒（取不到也算拒）
# 批准校验（WORKFLOW §5 合并三条件①）：
#   口径必须严：只看**每条评论的首行**、只在**首行以 `REVIEW:` 开头**的评论里取**最新一条**、
#   精确匹配（允许 ` nits=ok` 后缀）。不能做“任意位置子串匹配”——那会让“上轮 APPROVE 已作废”
#   “我没写过 APPROVE”这类评论也放行。
#   也不能取「全部评论的最后一条」：批准之后任何闲聊都会顶掉最后一条，等于用一句“收到”作废批准。
#   撤回请写成 `REVIEW: REQUEST_CHANGES @<sha>`（首行带 `REVIEW:`），仍会被这条规则拦下。
LAST_REVIEW=""
has_approve() {
    local n="$1" sha="$2" last
    last=$(gh pr view "$n" --json comments \
        --jq '[.comments[].body | split("\n")[0] | select(startswith("REVIEW:"))] | last // ""' 2>/dev/null) \
        || { echo "  approve: <fetch-failed>"; return 2; }
    LAST_REVIEW="$last"   # 回显给调用方：区分「没批准」与「首行格式不对」
    case "$last" in
        "REVIEW: APPROVE @$sha"|"REVIEW: APPROVE @$sha nits=ok") return 0 ;;
        *) return 1 ;;
    esac
}

checks_gate() {
    n="$1"; cnt=$(gh pr checks "$n" --json name,state \
        --jq '[.[]|select(.state!="SUCCESS" and .state!="NEUTRAL" and .state!="SKIPPED")]|length' 2>/dev/null) \
        || { echo "  check: <fetch-failed>"; fail "pr-checks"; return 1; }
    if [ "${cnt:-x}" != "0" ]; then
        echo "  check: ${cnt:-?} 项非绿（FAIL/PENDING）"
        fail "checks-not-green"; return 1
    fi
    return 0
}

# ---------- 子命令 ----------
cmd_status() {
    n="${1:-}"; [ -n "$n" ] || { echo "PR: FAIL 缺 PR 号"; exit 1; }
    if have_gh; then
        gh pr view "$n" --json number,title,isDraft,mergeable,headRefOid,url \
            --jq '"#\(.number) draft=\(.isDraft) mergeable=\(.mergeable)\n  head=\(.headRefOid)\n  \(.url)\n  \(.title)"' || fail "gh-view"
        if chk=$(gh pr checks "$n" --json name,state --jq '.[]|"\(.name) \(.state)"' 2>/dev/null); then
            [ -n "$chk" ] && printf '%s\n' "$chk" | sed 's/^/  check: /'
        else
            echo "  check: <fetch-failed>"; fail "pr-checks"
        fi
    else
        slug=$(repo_slug)
        python3 - "$slug" "$n" <<'PY'
import json,os,sys,urllib.request
slug,n=sys.argv[1],sys.argv[2]
tok=os.environ.get('GH_TOKEN','')
r=urllib.request.Request('https://api.github.com/repos/%s/pulls/%s'%(slug,n),
    headers={'Authorization':'Bearer '+tok,'Accept':'application/vnd.github+json'})
d=json.load(urllib.request.urlopen(r,timeout=25))
print('#%s draft=%s mergeable_state=%s\n  head=%s\n  %s'%(d['number'],d['draft'],d.get('mergeable_state'),d['head']['sha'],d['html_url']))
PY
    fi
}

cmd_create() {
    head=""; title=""; body=""; base="main"
    while [ $# -gt 0 ]; do
        case "$1" in
            --head) head="${2:-}"; if [ $# -ge 2 ]; then shift 2; else shift; fi;;
            --title) title="${2:-}"; if [ $# -ge 2 ]; then shift 2; else shift; fi;;
            --body-file) body="${2:-}"; if [ $# -ge 2 ]; then shift 2; else shift; fi;;
            --base) base="${2:-}"; if [ $# -ge 2 ]; then shift 2; else shift; fi;;
            *) echo "PR: FAIL 未知参数 $1"; exit 1;;
        esac
    done
    [ -n "$head" ] || { echo "PR: FAIL 缺 --head"; exit 1; }
    [ -n "$title" ] || title=$(git log -1 --format=%s "$head" 2>/dev/null)
    args=(--draft --base "$base" --head "$head" --title "$title")
    [ -n "$body" ] && args+=(--body-file "$body")
    if have_gh; then
        # 瞬时失败（GraphQL/TLS/timeout/rate limit）不得直接判死：
        # BG-74 实测过 `PR: FAIL gh-create` + 手动重跑即成，且当时看不到 gh 的原始错误。
        errf="/tmp/pr-create-err.$$"
        if ! act gh pr create "${args[@]}" 2>"$errf"; then
            err=$(cat "$errf" 2>/dev/null)
            case "$err" in
                *GraphQL*|*graphql*|*TLS*|*timeout*|*502*|*rate*|*abuse*)
                    echo "  ⚠ create 疑似瞬时失败（$(printf '%s' "$err" | tail -1)），重试 1 次" >&2
                    if ! act gh pr create "${args[@]}"; then
                        echo "  create 重试仍失败，gh 原始错误：$(printf '%s' "$err" | tr '\n' ' ')" >&2
                        fail "gh-create"
                    fi
                    ;;
                *)
                    echo "  create 失败，gh 原始错误：$(printf '%s' "$err" | tr '\n' ' ')" >&2
                    fail "gh-create"
                    ;;
            esac
        fi
        rm -f "$errf"
    else
        [ "$DRYRUN" = "1" ] && { echo "[dry] (urllib) POST /repos/<slug>/pulls head=$head base=$base"; return 0; }
        slug=$(repo_slug)
        python3 - "$slug" "$head" "$base" "$title" "${body:-}" <<'PY' || fail "api-create"
import json,os,sys,urllib.request
slug,head,base,title,body=sys.argv[1:6]
tok=os.environ.get('GH_TOKEN','')
payload={'title':title,'head':head,'base':base,'draft':True}
if body:
    payload['body']=open(body,encoding='utf-8').read()
r=urllib.request.Request('https://api.github.com/repos/%s/pulls'%slug,
    data=json.dumps(payload).encode(),
    headers={'Authorization':'Bearer '+tok,'Accept':'application/vnd.github+json','Content-Type':'application/json'},
    method='POST')
print(json.load(urllib.request.urlopen(r,timeout=30))['html_url'])
PY
    fi
}

cmd_ready() {
    n="${1:-}"; [ -n "$n" ] || { echo "PR: FAIL 缺 PR 号"; exit 1; }
    have_gh || { echo "PR: FAIL ready 需要 gh"; exit 1; }
    if [ "$DRYRUN" = "1" ]; then
        echo "[dry] 未校验 CI / 未校验 REVIEW 评论（dry-run 跳过）"
    else
        cur=$(gh pr view "$n" --json headRefOid --jq .headRefOid) || { echo "PR: FAIL 取 head sha 失败"; exit 1; }
        has_approve "$n" "$cur"; arc=$?
        if [ "$arc" = "2" ]; then echo "PR: FAIL no-approve-check（取不到 PR 评论）"; exit 1; fi
        if [ "$arc" != "0" ]; then echo "PR: FAIL no-approve（最新一条 REVIEW 评论首行 = ${LAST_REVIEW:-<无 REVIEW 评论>}；期望 REVIEW: APPROVE @$cur；见 WORKFLOW §5）"; exit 1; fi
        checks_gate "$n" || exit 1
    fi
    act gh pr ready "$n" || fail "gh-ready"
}

cmd_merge() {
    n=""; expect=""; signoff_text=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --expect-head) expect="${2:-}"; if [ $# -ge 2 ]; then shift 2; else shift; fi;;
            --signoff) signoff_text="${2:-}"; if [ $# -ge 2 ]; then shift 2; else shift; fi;;
            *) if [ -z "$n" ]; then n="$1"; shift; else echo "PR: FAIL 未知参数 $1"; exit 1; fi;;
        esac
    done
    [ -n "$n" ] || { echo "PR: FAIL 缺 PR 号"; exit 1; }
    [ -n "$expect" ] || { echo "PR: FAIL 缺 --expect-head <sha>（要与被审的 sha 绑定）"; exit 1; }
    [ -n "$signoff_text" ] || { echo "PR: FAIL 缺 --signoff \"<用户签发原话>\"（只给 flag 不算签发）"; exit 1; }
    have_gh || { echo "PR: FAIL merge 需要 gh"; exit 1; }
    cur=$(gh pr view "$n" --json headRefOid --jq .headRefOid) || { echo "PR: FAIL 取 head sha 失败"; exit 1; }
    if [ "$cur" != "$expect" ]; then
        echo "PR: FAIL head-mismatch（当前 $cur ≠ 期望 $expect）——push 过就得重新评审"
        exit 1
    fi
    if [ "$DRYRUN" = "1" ]; then
        echo "[dry] 未校验 CI / 未校验 REVIEW 评论（dry-run 跳过）"
    else
        has_approve "$n" "$expect"; arc=$?
        if [ "$arc" = "2" ]; then echo "PR: FAIL no-approve-check（取不到 PR 评论）"; exit 1; fi
        if [ "$arc" != "0" ]; then echo "PR: FAIL no-approve（最新一条 REVIEW 评论首行 = ${LAST_REVIEW:-<无 REVIEW 评论>}；期望 REVIEW: APPROVE @$expect；见 WORKFLOW §5）"; exit 1; fi
        checks_gate "$n" || exit 1
    fi
    branch=$(gh pr view "$n" --json headRefName --jq .headRefName) || { echo "PR: FAIL 取分支名失败"; exit 1; }
    if [ "$DRYRUN" = "1" ]; then
        echo "[dry] gh pr merge $n --squash --delete-branch --match-head-commit $expect --body 'signoff: $signoff_text'"
        echo "[dry] 合并后复核 state=MERGED；回 main、删本地 $branch、ls-remote 自检"
        return 0
    fi
    gh pr merge "$n" --squash --delete-branch --match-head-commit "$expect" --body "signoff: $signoff_text" || echo "  ⚠ gh pr merge 非零退出，下面用 state 复核"
    state=$(gh pr view "$n" --json state --jq .state 2>/dev/null) || state=""
    [ "$state" = "MERGED" ] || fail "merge-unconfirmed（state=${state:-?}）"
    git checkout main >/dev/null 2>&1 && git pull -q origin main >/dev/null 2>&1 || fail "sync-main"
    if git rev-parse --verify -q "refs/heads/$branch" >/dev/null; then
        if [ "$(git rev-parse "main^{tree}")" = "$(git rev-parse "$branch^{tree}")" ]; then
            git branch -D "$branch" >/dev/null 2>&1 || echo "  ⚠ 本地分支 $branch 未删（树已验一致，可手删）"
        else
            echo "  ⚠ $branch 与 main 树不同，未删（需人工确认）"
        fi
    fi
    if ! r=$(git ls-remote --heads origin 2>/dev/null); then
        fail "ls-remote"; echo "  ⚠ ls-remote 取不到，无法确认远端残留"
    else
        left=$(printf '%s\n' "$r" | awk '{print $2}' | grep -v 'refs/heads/main$' | tr '\n' ' ')
        [ -n "${left// /}" ] && echo "  远端仍有分支: $left"
    fi
    echo "  main = $(git rev-parse --short main)"
}

# 生成送审材料四行（WORKFLOW §5「送审材料形态」）：手抄最易错的就是 compare 的两个 sha，
# 2026-12-11 的 #99 就抄错了 base，导致 91% 的 diff 是别人的改动。
cmd_dispatch() {
    n=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --*) shift;;
            *) [ -z "$n" ] && n="$1"; shift;;
        esac
    done
    [ -n "$n" ] || { echo "PR: FAIL 缺 PR 号"; exit 1; }
    have_gh || { echo "PR: FAIL dispatch 需要 gh"; exit 1; }
    url=$(gh pr view "$n" --json url --jq .url) || { echo "PR: FAIL 取 url 失败"; exit 1; }
    base=$(gh pr view "$n" --json baseRefOid --jq .baseRefOid) || { echo "PR: FAIL 取 base 失败"; exit 1; }
    head=$(gh pr view "$n" --json headRefOid --jq .headRefOid) || { echo "PR: FAIL 取 head 失败"; exit 1; }
    # 取目的：新式标题（`## 目的 …` 后跟一行）或老式内联（`**目的**：…`）。
    # 两个坑：① 取不到必须**非零退出**（BG-70①：以前打印占位符却 rc=0，与正常结果同貌）；
    #         ② 老式那行用 sed 抽，不用 awk —— awk 在 C locale 下 sub() 按字节切，会残留半个 `：`。
    body=$(gh pr view "$n" --json body --jq '.body' 2>/dev/null) || true
    purpose=$(printf '%s\n' "$body" | sed -n 's/^\*\*目的\*\*[:：][[:space:]]*//p' | head -1)
    if [ -z "$purpose" ]; then
        purpose=$(printf '%s\n' "$body" | awk '/^## *目的/ { f = 1; next } f && NF { sub(/^[[:space:]]+/, ""); print; exit }')
    fi
    if [ -z "$purpose" ]; then
        echo "PR: FAIL 正文找不到目的段（需 ## 目的 或 **目的**：），请手填" >&2
        exit 1
    fi
    repo=$(gh pr view "$n" --json url --jq .url | sed -E 's#https://github.com/##; s#/pull/.*##')
    printf '%s
'         "请评审 PR：$url"         "确切范围（GitHub compare）：https://github.com/$repo/compare/$base..$head"         "目的：$purpose"         "请使用 代码审查 技能审查。"
}

cmd_cleanup() {
    echo "本地非 main 分支:"
    git for-each-ref --format='  %(refname:short)' refs/heads | grep -v '^  main$' || echo "  （无）"
    echo "远端非 main 分支:"
    if ! r=$(git ls-remote --heads origin 2>/dev/null); then echo "  <fetch-failed>"; fail "ls-remote"; return; fi
    printf '%s\n' "$r" | awk '{print $2}' | sed 's#refs/heads/#  #' | grep -v '^  main$' || echo "  （无）"
}

# ---------- 入口 ----------
need_git
args=()
for a in "$@"; do
    if [ "$a" = "--dry-run" ]; then DRYRUN=1; else args+=("$a"); fi
done
if [ ${#args[@]} -gt 0 ]; then set -- "${args[@]}"; else set --; fi
sub="${1:-}"; [ $# -gt 0 ] && shift || true
load_token || { echo "PR: FAIL git credential fill 未返回 token（检查 credential.helper）"; exit 1; }
case "$sub" in
    status)  cmd_status "$@";;
    create)  cmd_create "$@";;
    ready)   cmd_ready "$@";;
    merge)   cmd_merge "$@";;
    dispatch) cmd_dispatch "$@";;
    cleanup) cmd_cleanup;;
    *) echo "用法: bash tools/pr.sh {status|create|ready|merge|dispatch|cleanup} ... [--dry-run]"; exit 2;;
esac
echo "---"
if [ -n "$FAILED" ]; then echo "PR: FAIL $FAILED"; exit 1; fi
if [ "$DRYRUN" = "1" ]; then echo "PR: DRY-RUN $sub"; exit 0; fi
echo "PR: OK ${sub}"
exit 0
