# 缺陷与待办（BACKLOG）

> 规则：一条一行，带 ID；关闭时改成 `[x]` 并写明关闭依据（commit / 实测证据文件）。
> 归属方按 `docs/WORKFLOW.md` §1：代码 → A；文档 → C；只读诊断 → B；调研/评审 → D；流程 → 主 AI。

## 一、阻塞 B 路线验收（P0）

- [x] **BG-01 四段拿不到 4/4：B 段起 app 侧驱动器被冻**（决策完成，实现见 BG-17~BG-21）
  - 证据：`/proc/2198/task/2375/stack` = `do_freezer_trap`（线程级冻结，进程 stat 仍 S）
  - 归属：A（改代码）
  - 方向候选：把 phase driver 前移到 daemon（`kb run <a> <b> <c> <reportPath>`），app 只触发+显示
  - 决策：**ADR-0001 Accepted**（`docs/adr/0001-daemon-owns-automation.md`），实现拆成 BG-17~BG-21

- [x] **BG-34 虚拟屏 click 判据（原题「游戏 activity PAUSED、`input -d` 不投递」已被推翻）**
  - ① 结论 motion 通、仅 key 需焦点（详见 D-020）
  - ② 证据 → docs/evidence/20261121-2201-BG-34-closeout.md
  - ③ 解除对 P0-A D 段（唤醒+定向点击）的阻塞

- [ ] **BG-02 C 段（息屏 60s）从未真正测过**
  - 因 BG-01 连带阻塞；daemon 心跳在后台无空洞（645 拍/644s/maxGap 1004ms）只是旁证，不是 C 段数据
  - **测法按 ADR-0001 §4 改**：先确认游戏 `displayId:19` 的 SCREEN_BRIGHT_WAKE_LOCK 已释放，再同记 `maxGap` 与 `suspend_stats/success` 前后差值
  - 归属：A

## 二、流程与工具（P1）

- [x] **BG-03 门禁已脚本化** —— `tools/gate.sh` 五项一键 PASS/FAIL
  - 关闭依据：CI `static-gate` 多次 success；本地 `GATE: PASS`
  - 遗留：D 的 5 条评审意见未落地 → 见 BG-13
- [x] **BG-04 基线提交含 B v1 代码**，无法按提交粒度回溯 B 的改动
  - 已缓解：非 SemVer 旧 tag 已删除，改用 `v0.2.0-b1`；从此往后 A 必须小步提交
- [x] **BG-05 HANDOFF §11.7 里 C 的 chat_id 笔误**（`...dbd1d278198e` 应为 `...dbd1c278198e`）
  - 归属：主 AI
- [x] **BG-26 `super_admin:shell` 默认 cwd 无效，`app_process` 启动期 SIGSEGV**
  - 现象：`System_specialProperties → __strncat_chk` 空指针崩，`getcwd()` 返回 NULL；所有 `app_process` 调用必先 `cd /data/local/tmp`
  - `env -i` 不能绕过，反而变成 rc=0 全空跑（更难查）
  - 关闭依据：`docs/HANDOFF.md §十二 已知坑` 已入册 + 交接包 §4 复述（`docs/evidence/20261115-0057-BG-21-pilot.md §0` 为原始发现）
- [x] **BG-36 README / HANDOFF 状态腐坏收口** —— `README:11` 的「下一步」与 `README:86` 的 APK 字节过期、缺四层进度；`HANDOFF §零`「插拔点未接 / 待办 13:14」作废；`docs/handoff/20261118-2200-main-ai.md` 已被取代
  - 证据：README「进度分档（2026-11-22）」表 + `HANDOFF §零` ⏳ 行；`docs/handoff/` 剩 4 包 + README
- [x] **BG-37 DECISIONS 单条字节超限 + gate ⑦ 不校验单条** —— 现查 **7 条**超 300 B：D-010 342 / D-012 331 / D-015 391 / D-016 391 / D-017 363 / D-018 320 / D-019 411；gate ⑦ 只 `grep -c` 条数、不判单条
  - 决定（D-031）：分段生效——只判新增条目 ≤300 B；存量 7 条已标「历史超标」豁免；⑦ 待加单条校验（仅新增）
  - 已落（2026-11-25）：⑦ 增「D-031 之后的新增条目（编号 >31）单条 >300 B → FAIL」；⑩ 增「存量超限必须标『历史超标』」。负向实测：造 D-099(374B) → `[7/12] FAIL decisions-entry-too-big`
- [x] **BG-38 gate 加文档类机器判据（4 项）** —— ⑨ 引用存在性 ⑩ DECISIONS 单条字节 ⑪ 自述数字比对 ⑫ 交接包唯一性
  - ⑨ 引用存在性：只查 `README.md` 与 `docs/**/*.md`，**排除** `docs/HANDOFF.md`（历史台账）与 `docs/handoff/*.md`（历史包本身）；相对链接按所在文件解析、代码块内路径也校验；跳过含 `YYYYMMDD` 的模板占位；**同一行内出现「已删 / 已被取代 / 已作废」标注则放行**；路径含 `*` 或以 `/` 结尾（通配/目录）不按文件名校验；不存在且无标注即 FAIL
  - ⑩ DECISIONS 新增条目 ≤300 B（从 D-031 之后算，存量豁免）：先**告警不 FAIL**；转 FAIL 条件 = **BG-37 关闭当日**
  - ⑪ 自述数字比对（只查三类，其余不查）：① 任意 `.md` 里同一行出现 `<docs/handoff/某包>.md` 与「N 行」时，用 `wc -l` 与该包实际行数比对（这类描述通常写在 `docs/HANDOFF.md` / `docs/handoff/README.md`，不在包自身）；**引用的包不存在则 SKIP**；② `[x] N 项 / [ ] M 项` vs BACKLOG 实际计数；③ 提到 APK 字节时 vs `ls -l`，**产物不存在则 SKIP**；不一致即 FAIL
  - ⑫ 交接包唯一性：`docs/handoff/` 按四类分组各只允许 1 份 —— `-main-ai`（主 AI）/ `-e<N>-handoff`（交接包位）/ `-d-reviewer`（评审）/ `-BG-<号>-`（写手包）；以现有 4 包自验：`20261121-2110-main-ai` / `20261118-1359-e1-handoff` / `20261118-1420-d-reviewer` / `20261118-2335-BG-34-readonly-probe` 各归一类；任一组超 1 份即 FAIL
  - 依据：BG-36 三轮里死链 / `143 vs 123` / 7 条超限全靠人眼抓；且 ⑨ 若不加豁免会当场把本仓判 FAIL
  - 已落（2026-11-25，gate 由 8 项改 12 项）：⑨ 引用存在性（扫已入库 md，计数现跑为准）｜⑩ 存量标注｜⑪ 自述数字（三类）｜⑫ 交接包唯一性。
  - **已知盲区**：`docs/evidence/*.md` 整目录不查引用（17 个文件），理由＝时点证据应冻结（与 ⑪③ 同口径）；可选加强＝对 evidence 只报告不 FAIL。
  - 实现偏差（三处，均有理由）：① **⑫ 按 BG-39/D-026 后的两类制实现**（`-main-ai` ≤1、`-d-reviewer` ≤1；`-e<N>-handoff`/`-BG-` 出现即 FAIL），原文「四类各 1 份」已被 BG-39 取代；② **⑨ 只校验带已知顶级目录前缀且带扩展名的 token**，裸文件名/运行时文件名/绝对路径不校验（否则 `Device.kt`、`filesDir/...`、`x.apk` 全成误报），豁免词加「未入库/跟丢」；③ **⑪③ 只比 `app/build/outputs/apk/…` 现役产物路径**，`docs/evidence/`（时点证据）与「现查/不要引用/曾为」的行豁免。
- [x] **BG-39 交接包按 D-026 重写（四类 → 两类）** —— D-026 已取消写手/文档/交接包三岗，但 `docs/handoff/` 仍是 4 份包对应 4 个岗位：`-e1-handoff`（交接包位，已取消）、`-BG-34-readonly-probe`（写手，已取消）、`-d-reviewer`（11-18 旧包）、`-main-ai`（岗位在但内容过时）；`docs/handoff/README.md` 仍写「一个写手位 / 四类交接包 / 由交接包 E 撰写」；`docs/HANDOFF.md:405-408` 四处「（当前）」指针指向它们
  - 动作：删 3 份（`20261118-1359-e1-handoff` / `20261118-2335-BG-34-readonly-probe` / `20261118-1420-d-reviewer`）；README 改为「两类（主 AI / D）」并删「由 E 撰写」；`HANDOFF.md` 指针同步；`20261121-2110-main-ai.md` 按现行规则（C 模式、D-026 角色、§5 八条、D-030/031/032）重写
  - 前置（**已解除**）：包内唯一独有知识「`monkey` 会把 `accelerometer_rotation` 写成 1」已落到 `Device.kt` KDoc，并有真机单变量对照证据（`docs/evidence/20261125-0617-monkey-vs-amstart-rotation-真机对照.md`）；`Device.startApp()` 已改 `am start`（#59）
  - 证据：当时 `docs/handoff/` 只剩 `20261125-0852-main-ai.md` + README（后由 PR #85 换成 `20261129-0906-main-ai.md`）；README 已改两类；`HANDOFF.md §十二` 指针已同步；旧 4 包已 `git rm`
  - 归属：主 AI；抽审（记录类，不阻塞）

- [x] **BG-45 CI 提交规范差异**：CI 比本地 `gate.sh` 多一条 Conventional Commits 检查。**已治本**（`fix/gate-no-merges`：`git rev-list --no-merges`，按对象类型豁免 merge —— 同时堵住「`Merge …` 开头的普通提交可绕过」的反向漏洞）；`WORKFLOW §3` 描述已同步（2026-11-25）
- [x] **BG-46 draft PR 转正通道**：REST `PATCH draft:false` 返回 200 但静默不生效；须 GraphQL `markPullRequestReadyForReview`（用 `node_id`）；已落 `docs/WORKFLOW.md §5`（2026-11-25）
- [x] **BG-47 AGENTS 余量告急**：46 行 / 5,057 B（上限 50 / 5,120，仅余 63 B）；任何新增前必须先删一条（D-015）；「杀自起后台进程」自查命令已补（`pgrep -f 'logcat -s'`）；余量重算：`wc -l -c AGENTS.md` 现查
- [ ] **BG-53 gate ⑨ 给不出「顶层目录被删」的反面证据**：白名单只认 `app|docs|poc|tools|vendor|patches|gradle|dist|build` 前缀且须带扩展名，`skills/` 这类顶层目录不在内；且只扫 `README.md` + `docs/**/*.md`，不扫 `AGENTS.md`/`PROGRESS.md`/`CHANGELOG.md` → 删掉一个顶层目录后 ⑨ 照样 PASS
  - 口径：删除类改动的安全证据一律用 `git grep -i <dirname> -- . ':!<dirname>'` 计数 = 0，并在 commit 尾行留数（PR #84 即此法）
  - 归属：主 AI；必审（改 `tools/gate.sh`）
- [ ] **BG-70 PR #99 遗留三条（`dispatch` 的两个口子 + printf 写法；检查表 5 ⚠，用户裁定不修只记录）**
  - ① `cmd_dispatch` 的 `目的` 提取只认 `## 目的` 标题式；老式正文 `**目的**：…`（#83 及更早）取不到 → 回落到占位符 `<从 PR 正文「目的」段取一句>`，**但 rc=0、末行仍 `PR: OK dispatch`**。占位符与正常结果同貌，最容易被直接粘进材料——而这正是本单要根治的「漂」
  - ② §5 模板写「目的：<原始动机，**一句话**>」，而 `dispatch` 是**整段搬运**（#99 自己那条就 3 句）→ 规则与工具产物不一致，需二选一定稿（「一句话」改「一段」，或 dispatch 截首句）
  - ③ `cmd_dispatch` 里 `printf` 的格式串含**真实换行**而非 `\n`：现在能跑、输出正确，但被编辑器/格式化工具折行就坏，且读起来像漏字符
  - 归属：主 AI；必审（改 `tools/pr.sh` + `docs/WORKFLOW.md`）
- [ ] **BG-71 BG-43 证据的局限仍写 `n=1`，而正文已有两次测量（PR #98 第 2 轮 🟢#1）**
  - 现状：`docs/evidence/20261210-2308-BG-43-game-ocr-in-apk.md` §4 第 3 条写「n=1」，但 §1.1 已加第二次测量（`did=12`，同画面）→ 实际是 **n=2（同画面、两次会话，非独立场次）**
  - 危害：局限写小了会让人低估「抖动」这个结论的支撑度，而抖动（0.9974→0.8922）正是本轮收回过度结论的核心证据
  - 修法：改成「n=2（同画面两次会话，非独立场次）；`ocr` 首测 1,569 ms 含 `TextSystem` 首建，次测 763 ms」
  - 归属：主 AI；抽审（纯 docs）
  - 扩展（PR #80）：`AGENTS.md` 与 `tools/*.sh` 同样不在 ⑨ 扫描面（⑨ 只枚举 `README.md` + `docs/*.md`）→ AGENTS 里写的 `bash tools/teardown.sh` 改名/移动后无人发现
  - 扩展（PR #82）：⑨ 只枚举 `README.md` + `docs/*.md`，⑤ 只扫 `.github/` 下代码类扩展名（不含 `.md`）→ `.github/**/*.md` 里新增的仓内引用（如 PR 模板里的 `tools/gate.sh`/`AGENTS.md`）同样永不校验
- [x] **BG-72 `module/ocr` 解禁（2026-12-11 完成）**：6/6 可加载，且 OAS 自己的 `Digit` 可构造、`after_process('I234')` → `1234`（int）；证据 `docs/evidence/20261211-2147-BG-72-ocr-unexcluded.md`
  - 三个卡点：`zerorpc` → 空 shim（`app/src/main/python/zerorpc.py`）；`cn2an` → Chaquopy 有轮子（0.5.24 + proces）；`deploy` → **vendor 补丁** `patches/bg72-server-init-deploy-optional.patch`（`module/server/__init__.py` 的 deploy.logger 改成 try/except）
  - **踩坑**：`exclude` 写在 `python{}` 块里对**整组源根**生效，所以 app 侧同名包（`app/src/main/python/deploy/`）也会被一起排除 ⇒ 覆盖被 exclude 的 vendor 目录只能走 `patches/`
  - **余**：未调 `BaseCor.ocr()`（需 config+模型+截图）；`module/config` 仍缺 pydantic；APK 69.4→**85.6 MB**；`deploy` 只补了 logger，其它 `deploy.*` 仍不可用
- [ ] **BG-73 PR #102 遗留三条**
  - ① `ocr_modules_probe` 的 `find_spec("module.ocr")` 不够硬：`module/`、`module/ocr/` 都**没有 `__init__.py`（namespace package）**，只要目录在就算成立 ⇒ 将来若只 exclude 部分文件或保留空目录，会把「没打包」误报成「缺包」，正好背离证据 §4 想防的误读。改判具体模块（`find_spec("module.ocr.base_ocr")`）或判某个必然存在的文件
  - ② 证据 §5 没点明关键事实：`module/ocr/ppocr.py` 就是 `class TextSystem(ppocronnx.predict_system.TextSystem)` ⇒ 解禁后 OAS 的 `Full`/`Single` 会自动**复用我们的 shim**，不会引入第二套 OCR。这是「解禁风险低」的核心论据，应补一句
  - ③ 证据 §7 复现用 `grep OAS_OCRMAT | tail -1`：探针是**分片输出**，本次单片所以没事，`rows` 一多就只拿最后一片——正是 BG-68 要防的那类腐坏；应写拼接版或注明「当前单片」
  - 归属：主 AI；① 必审（改 `app/`），②③ 抽审（纯 docs）
- [ ] **BG-74 `pr.sh create` 把瞬时 GraphQL 失败当硬失败**：本轮 `pr.sh create` 报 `PR: FAIL gh-create`，随后手动同样的 `gh pr create` 一次成功 —— 说明是瞬时错误；但脚本既不重试也不回显原始错误，于是「没建成」与「建成但查不到」两种状态混在一起（我当时只能手动重跑）
  - 方向：失败时回显 `gh` 的 stderr 原文，对明显瞬时错误（GraphQL/timeout/502/rate limit）重试 1 次
  - 归属：主 AI；必审（改 `tools/pr.sh`）
  - 归属：主 AI；必审（改 `app/`）
- [ ] **BG-75 `fetch_vendor.sh` 遍历化的四个边界（PR #104 第 2 轮 🟢×3 + 💡×1）**
  - ① **空 `patches/` 会报 `CHECK: OK`**：`for pf in $(ls "$PATCH_DIR"/*.patch)` 循环 0 次 → `BAD` 保持 0。门禁最忌「没东西可查」被当成「查过了」；应循环前判空并 FAIL（实测 `PATCH_DIR=/tmp/nonexist` 即误报）
  - ② **补丁顺序只靠文件名字母序**：现为 `bg72-…` < `oas-3.13.patch` < `p0b-…`，三者改的文件不重叠所以没炸；将来两个补丁改同一文件时顺序不可控。建议 `NNNN-` 前缀（P0-B 早提过）
  - ③ **`strip_level` 只看补丁第一行**：混合风格（部分 `--- a/`、部分绝对路径）会误判 level；好在会 FAIL 而非静默应用错位。当前三个补丁均单一风格
  - ④ （上轮遗留 💡）APK **69.4→85.6 MB** 归因仍是「cn2an/proces 及 numpy/pillow 重装」混写，压体积前需拆开量一次
  - 归属：主 AI；①②③ 必审（改 `tools/fetch_vendor.sh` / 改补丁名）、④ 抽审（量体积）
- [ ] **BG-76 门禁自身的三个边角（PR #105 第 1 轮 🟢×3）**
  - ① **`[S4]` 只判退出码 → 「跳过」长得像「通过」**：`test_approve.sh` 缺 `jq` 时是 `SKIP` + `exit 0`，于是 `[S4] OK`。这跟 `[S3]` 第一版 grep 空壳是同一类病（没测也算过）。应捕获输出，含 `SKIP` 时打印 `[S4] SKIP` 并 `fail`
  - ② **`[S3]` 只认名字不认状态**：补丁被判 `broken` 时 `fetch_vendor --check` 也会打印它的文件名 → S3 仍 OK。设计上只管「孤儿」没错，但文案「均被识别」容易被读成「补丁都对」。应带状态摘要（applied/broken 计数），broken>0 至少降为警告
  - ③ **`[S3]` 吞掉 fetch_vendor 的失败原因**：`CHKP=$(… || true)` 后若 fetch_vendor 异常退出且未打印文件名，gate 只显示「未识别: x.patch」，看不到原始错误；S4 有 `printf … | tail -3`，S3 没有
  - 归属：主 AI；必审（改 `tools/gate.sh`）
- [ ] **BG-77 门禁的第 3 层没固化：每个 `[S]` 项都要有「能把它打红的反例」**
  - 现状：`[S3]` 是靠**临时**做变异测试才证伪第一版 grep 空壳的（把 `fetch_vendor.sh` 退回硬编码 → `GATE: FAIL orphan-patch`），那次操作**没写进任何脚本/文档**；下次改门禁，同样可以“看起来对”就合入
  - 目标形态：`tools/` 下新增一个反例脚本（`test_gate_items`），对每个 `[S]` 项构造一个必然变红的反例，跑 gate 断言 `GATE: FAIL <该项名>`，再还原；由 `[S4]` 自己调用（门禁自证）
  - 三个现有项的反例：`[S1]` 临时造语法错脚本 → 期望 `FAIL shell-syntax`；`[S3]` 把 `fetch_vendor` 退回只认一个补丁 → 期望 `FAIL orphan-patch`；`[S4]` 让某个 selftest 必然失败（或输出 `SKIP`）→ 期望 `FAIL selftest:*`
  - 约束：反例必须**可逆**（`cp` 备份 + `trap` 还原，失败也不留脏文件）；不得在仓库留下临时脚本
  - 前提：先做 **BG-76①**（`[S4]` 需把 `SKIP` 当未测），否则「反例脚本自身 SKIP」又会假通过
  - 归属：主 AI；必审（新增 `tools/` 下反例脚本 + 改 `tools/gate.sh`）
  - 来源：本会话 PR #105 的临时变异测试，未固化
- [ ] **BG-54 §5 检查表没有 PR 正文项 → PR 模板的两个「必填」是纸面必填**：`WORKFLOW §5` 八条全看 diff/文件，`gate.sh` 不读 PR 正文（`grep -c 'gh pr'` = 0）→ 作者空着交、审查方按 §5 照样能给 PASS（与 D-014「只写文档不写门禁，靠自觉必然失效」同型）
  - 方向：规则单（另开一单；编号届时按 `DECISIONS.md` 末条现取，勿预设）重写 §5 时加第 9 项「PR 正文：验证段有命令+结果、缺点与未做非空、无自测值冒充结论」
  - 归属：主 AI；必审（改 `docs/WORKFLOW.md`）
- [x] **BG-55 `tools/pr.sh` 不校验「审查 PASS」→ CI 绿 + 有签发就能合**：服务端 `required_pull_request_reviews=null`，`ready`/`merge` 只校 CI 与 `--expect-head`；`REVIEW: APPROVE @<sha>` 机制属 D-037 规则单，落地后须在本脚本补一道校验（用户 2026-11-30 裁定：先维持现状，此项作为 D-037 的前置依赖）
  - 归属：主 AI；必审（改 `tools/pr.sh` + `docs/WORKFLOW.md`）
  - **已闭环（PR #86）**：`ready`/`merge` 加同一道闸——最新一条 `REVIEW:` 评论不是 `REVIEW: APPROVE @<headRefOid>` 则 `PR: FAIL no-approve`；回归 `bash tools/test_approve.sh`（11 例）
- [ ] **BG-56 `tools/teardown.sh:18` 注释把 proot 的 rc 标成「真机实测 rc=2」**：设备（toybox 0.8.9）实测 `ls -d` 无匹配 rc=**1**，GNU coreutils 9.4 才是 2；⑧ 的 sentinel 逻辑不依赖该值，故只错在注释结论（2026-11-30 因 PR #79 的 D-034 理由反查发现）
  - 归属：主 AI；必审（改 `tools/teardown.sh` 注释）
- [x] **BG-57 `tools/test_approve.sh` 没被任何门禁调用**（**2026-12-11 已接**：`gate.sh` 新增 `[S4] 工具自测`，会跑 `test_approve.sh` 与 `test_pr_ops.sh`，失败即 `fail selftest:*`）
  - 方向：`gate.sh --static` 加一项（缺 `jq` 时打印 SKIP 计 PASS），或先挂到 `.githooks/pre-push`
  - 归属：主 AI；必审（改 `tools/gate.sh` 或 `.githooks/`）
  - 来源：PR #86 第 5 轮 💡#1
- [ ] **BG-58 `nits=ok` 后缀一符两义**：①「🟢/nit 可自行处理后合并」（仍需对**新 sha** 重出 APPROVE）；②「纯 rebase 增量为空，免重跑 8 项」。机器只看后缀、分不出是哪种，读者也易误读为「空增量的批准顺带授权了 nit 改动」
  - 方向：空增量改用独立后缀（如 ` rebased`）；或 §5 补一句「两种用途共用后缀，但都仍需对新 sha 重新 APPROVE」
  - 归属：主 AI；必审（改 `docs/WORKFLOW.md` + `tools/pr.sh` 的 `case` + `tools/test_approve.sh` 用例）
  - 来源：PR #86 第 5 轮 🟢#2
- [ ] **BG-59 AGENTS 余量只剩 22 B**：实测 `48 / 5098 B`（上限 5120）；#86 为「可 `gh pr comment` 发结论」加了 35 B 而未腾位，下一条规则进来前必须先删（D-015）
  - 方向：删一句已废历史腾等量空间（候选：会话名册里的旧棒次）
  - 归属：主 AI；必审（改 `AGENTS.md`）
  - 来源：PR #86 第 4 轮 🟢#4、第 5 轮 🟢#3
- [x] **BG-60 送审材料四行式未成文**（**2026-12-10 已落盘**：`docs/WORKFLOW.md §5` 新增「送审材料形态（四行式，逐字）」，含 `text` 围栏模板、禁增删行、围栏是形态要求、compare 用两个 40 位 sha）
  - 触发：同一会话里错三次（漏 compare URL 并抄检查表 / 漏技能行 / 漏代码围栏）——根因一直是「无可抄模板」
- [ ] **BG-61 `pr.sh` 的 approve 闸没有「抽审免 APPROVE」通道，与 `AGENTS §1` 直接冲突**：§1 写抽审（`PROGRESS`/`BACKLOG`/`README`/`CHANGELOG`/`docs/(handoff|evidence|research|reviews|adr)`）「不阻塞合并」，但 `ready`/`merge` 一律要求最新一条 `REVIEW: APPROVE @<headRefOid>` ⇒ 抽审单要么让审查位白跑一趟、要么只能绕开 `pr.sh` 直用 `gh pr merge`
  - 实例（2026-12-04）：PR #88（只改 `docs/BACKLOG.md`）用户签发「合」后无 APPROVE 评论，按 §1 用 `gh pr merge --match-head-commit` 合并，绕闸已在 PR 正文与你当前对话里披露
  - 方向：给 `pr.sh` 加显式入口（如 `--tier audit`）**且必须机器判定改动文件全在抽审白名单**（查 `git diff --name-only <base>...HEAD`），否则「抽审」会沦为万能绕闸口令
  - 归属：主 AI；必审（改 `tools/pr.sh` + `AGENTS.md §1`）
  - 来源：合并 #88 时暴露
- [ ] **BG-62 device 探针的产物化收尾（3 处小改，来自 PR #92 第 1/2 轮 🟢）**
  - ① `app/build.gradle` 的 exclude 删在 `sourceSets.main` → debug/release **都带** 33 个文件（+231 KB）与 Windows/桌面分支；应按变体或加 `-Pwith-device` 开关
  - ② `device_probe` 的 33 条模块清单是**硬编码**；应改 `pkgutil.walk_packages`（或构建时生成清单），否则新增模块静默漏项
  - ③ `PROGRESS` 余量仅几字节，下次改它要先等量删（D-015）
  - 归属：主 AI；必审（改 `app/build.gradle` + `app/src/main/python/android_entry.py`）
- [ ] **BG-63 改了实现没回头改说明（PR #92 第 3 轮 🟢#1/#2）**
  - ① `docs/evidence/20261206-0052-…:92` 的复现命令仍是 `grep OAS_DEV … | tail -1`；分段打印后它只拿到第 6 片（`part 6/6 …`），拼不出完整 JSON —— **恰好制造 §2.5 想防的那种「看起来被截断」误判**。改法：先 `sed -E 's/.*part [0-9]+\/[0-9]+ //' | tr -d '
'` 再 `python3 -m json.tool`，并标注期望 `chars=3894 / rows=33`
  - ② 同文件 §1.3 仍写「自检里加一段 `Log.i("OAS_DEV", PyRuntime.call("device_probe"))`」，而实现已改为切 700 字符分片 + `part i/n`
  - 归属：主 AI；抽审（纯 `docs/`）；用户 2026-12-10 裁定「不修，记录即可」

- [ ] **BG-48 wheel 检查脚本（tools/ 下）+ CHAQUOPY 文档**：查依赖能否进 APK（cp313/arm64 有无轮子）；把 `import java.io` 不成立、`assets.open()` 是 Java 流、相对导入 beyond top-level、`module/ocr/**` 被 exclude 等坑写成文档。**触发**：下次因打包失败卡住时
  - 恢复说明：2026-11-27 立单（分支 `docs/backlog-5-todos`/`73c3b24`），**未开 PR 即换棒、从未进 main**；2026-12-06 从该分支找回原文字，编号保持 BG-48~52（补上编号空洞）
- [ ] **BG-49 OAS 模块烟测脚本（tools/ 下）**（**2026-12-06 已在 APK 内首跑**：探针落在 `android_entry.device_probe()` + 自检 `OAS_DEV`，未放 `tools/` —— 因为需要 Chaquopy 运行环境，宿主机脚本测不到打包效果；结果 33 模块**仅 4 可跑**，见 `docs/evidence/20261206-0052-BG-49-device-import-matrix.md`）：OAS `module/*` 逐个 import → 出「可跑 / 缺哪个包」矩阵，把"全功能跑在安卓端"变成可度量。**触发**：`module/device` 解禁前
- [ ] **BG-50 真机诊断脚本（tools/ 下）**：流式 logcat 落盘、ANR/tombstone/meminfo/cpufreq、`perfetto`/`simpleperf` 采样（两者设备自带，已验证）。**触发**：下次要定位性能/崩溃时

## 三、设备侧隐患（P2）

- [ ] **BG-06 `screen_off_timeout=1800000`（30 分钟）疑似被改坏未还原**
  - 归属：需用户点头后由 A 改回 60000
- [ ] **BG-07 陈旧 `server.pid` 可能指向被复用的 pid**
  - A 已加 cmdline 校验（kill 前验证 MAIN_CLASS），风险降为低；收尾时建议清 pidfile
- [ ] **BG-08 `pkill -f` / `pidof` 看不见不代表不存在**（cmdline 匹配会撞到自己的 shell，造成假 pid / 漏判）
  - 归属：A；建议统一用 `/proc/<pid>/cmdline` 遍历 + 排除自身

## 四、待回收的回执（P3）

- [ ] **BG-09 B 已给旋转结论，但 logcat 无写入记录，定责仍为「证据不足」**
- [ ] **BG-10 C 的 README / THIRD_PARTY_NOTICES 改动未复核**
- [x] **BG-11 D 的 daemon 长存调研结论未回传** —— 关闭依据：该调研（`docs/research/20261116-android-background-keepalive.md`）**从未入库**，结论以入库文档为准，处置见 **BG-33**

## 五、流程落地实况（P1）

- [x] **BG-33 旧 D 自述的两份 `docs/research/*` 调研从未入库** —— 处置（主 AI，2026-11-18）：**认丢、不重做**
  - 跟丢的两份：`docs/research/20261115-android-vdisplay-background.md`、`docs/research/20261116-android-background-keepalive.md`
  - 实查（2026-11-18，main = `6fe46aa`）：`docs/research/` 目录**不存在**；`git log --all -- docs/research` 空；`git log --all --diff-filter=A` 里 `research|vdisplay|keepalive` 只命中 `KeepAlivePoc.kt` / `KeepAliveService.kt` / `poc/frames/vdisplay_*.png` → 从未入库，不是被删
  - 不重做的依据：两份主题的结论已落在入库文档——虚拟屏／出帧／freezer 判定见 `docs/BACKGROUND.md` §二/§三/§五/§七（含 AOSP 14 两条事实与 7 项判据实测）；后台保活见同文件 §九 第 1 条（Python 识别线程仍会被 freezer 冻 → 前台服务 + WakeLock）与 `docs/PORTING.md` §6；实现侧见 `app/src/main/java/org/onmyoji/oas/android/service/KeepAliveService.kt`
  - 若日后某条结论必须引「原文」：先查上述文件；确实缺才派 D 重做（联网重写，两份各开一个 PR，不得与代码 PR 混）
  - **2026-11-18 补记**：`docs/research/` 目录已在本日建立（首个文件 `docs/research/20261118-inapp-virtualdisplay-preview.md`，属 **BG-35** 调研）→ **跟丢的那两份仍不重做**，本条结论不变；日后新增 research 文件一律按「谁调研谁给结论、主 AI 落盘」办
  - 归属：主 AI（记账）；重做时 → D

- [ ] **BG-12 用户的 classic PAT 仍未 revoke（安全，最高优先）**
  - 该 token 已出现在对话中，并已用于建仓 / 推送 / 开 PR / 改可见性
  - 要求：GitHub → Developer settings → 撤销；改用 fine-grained、单仓、90 天
  - 归属：用户（主 AI 无法代做）
- [x] **BG-13 `gate.sh` 的 5 条评审意见已落地**
  - L118 `[ "$PASSED" = "$TOTAL" ]` 在 `$TOTAL` 缺失时被 `set -u` 中断，GATE 行不输出
  - L143 固定 `sleep 240`，余量仅 55 秒，易误报
  - L229 正则排除空格，`wm size 1280x720` / `wm size -100x100` 全漏检
  - L221 只扫 `app/src` 与 `poc/displayserver/src`，漏 `tools/`、`*.kts`
  - 关闭依据：PR #4 → `f029b6a`；`gate.sh --static` = `GATE: PASS`，并实测能拦住 `wm size 1280x720`
- [x] **BG-14 服务端强制已生效** —— `static-gate` strict + `enforce_admins=true` + 禁 force push
  - 依据：PR #1 / PR #2 的 `mergeable_state` 均从 `blocked` 变 `clean`
- [x] **BG-15 缺 CHANGELOG** —— 已建 `CHANGELOG.md`（Keep a Changelog 1.1.0）
- [x] **BG-16 文档漂移** —— `docs/HANDOFF.md §11` 与 `docs/WORKFLOW.md` 的旧 tag 名已统一为 `v0.2.0-b1`
  - 归属：C

## 六、ADR-0001 实现拆分（P0，按顺序做，每项一个 PR）

- [x] **BG-17 daemon 环境自检（root 域守卫）** —— 已实现（PR #6）
  - 启动时校验：父进程不在 app 域、自身 `oom_score_adj <= -900`、自身 `/proc/self/cgroup` 的 `memory` 行不含 `/apps/`
  - 判据修正：**不用 cmdline 子串**（`su -c "CLASSPATH=/data/user/0/org.onmyoji.oas.android/..."` 会合法带包名，会误杀生产路径），改读父进程 cgroup
  - 日志双写：`/data/local/tmp/oas-daemon.log` + app cache `server/daemon.log`
  - 实测：生产路径 `envcheck: ppid=25293 parent_memory_cgroup=4:memory:/ → OK`
  - 归属：A；关闭依据：commit `846f134` + `bcd8066`
- [x] **BG-18 daemon 持 PARTIAL 语义 wake lock** —— 已实现（PR #6）
  - 实现方式修正：`PowerManager` 在 `app_process` 下取不到（`getSystemContext()` null → NPE），改走内核 `/sys/power/wake_lock`（tag `oas:daemon`）
  - reaper 兜底：`kill -TERM` 不跑 shutdown hook，会漏释放导致**永不休眠**；已加 `sh` 守护子进程循环 `kill -0` 探活后 `wake_unlock`
  - 四路释放：正常 exit / 服务循环结束 / finally / shutdown hook，外加 reaper 第五道
  - 实测：`held=[oas:daemon]` + 1 个 reaper；`kill -TERM` 后 `lock=[]`、`reaper=0`、`daemon=0`
  - 归属：A；关闭依据：commit `0de9b89`
- [x] **BG-19 `kb run <a> <b> <c> <displayId> <reportPath>`：driver 前移进 daemon** —— 已实现（PR #9 → `753dd9e`）
  - 段循环、读心跳 JSONL、算 maxGap / framesΔ、写 txt+json 报告都在 daemon；`SocketServer` 新增 `exec(String)`，`Main` 新增 `--cmd/--wait`（不起 APK 也能验）
  - 判据 fail-closed：`lines >= max(1, ceil(sec*0.8))` 且 `maxGap <= 5000ms`；0 秒段不许空过、缺段标 `skip` 且不算 pass、`n/4` 分母恒 4（D 的 4-eyes FAIL 已在 `0671407` 返工）
  - 实测：`kb run 5 5 5` → `4/4`；`kb run 0 0 0` → `0/4`；证据 `docs/evidence/20261114-2330-BG-19-daemon-kb-run.md`
  - **未覆盖**：真实虚拟屏下 `frames` 是否递增 → BG-24；C 段真熄屏 → BG-21
  - 归属：A → A2 接力完成
- [ ] **BG-20 app↔daemon 改短连接**
  - 每次请求新建连接 + 超时 + 重连，不假设长连接（freezer 会掐 socket）
  - 归属：A；验收：daemon 重启或 socket 被断开后，app 下一次操作自动恢复
- [ ] **BG-21 C 段真测与数据判读** —— 本轮先做**预实验（pilot）**，过 gate 才做正式测
  - 预实验只回答方法学问题：探针读得到吗（P1）；能不能造出阴性对照让 `suspend_stats/success` 真的 +1（P2）；`--wakelock on/off` 这组对照有没有灵敏度（P3）；60s 够不够、`maxGap` 阈值 5000ms 是否合适（P4）
  - gate 三条：G1 四个探针都有明确值 / G2 至少一条路能让计数增长 ≥1 / G3 `kb run` 在本分支可直接跑且报告落盘。全绿才做正式测；不绿则改探针或提前触发 BG-22 取舍决策
  - **纪律**：预实验数据一律不得写进「通过/不通过」结论，只用于校准方法与阈值；预实验失败也算有效产出（避免跑完 60s 才发现测不到）
  - 归属：A4（执行）+ 主 AI（复核数字、定 BG-22 取舍、写 evidence）
  - **2026-11-15 状态**：pilot 已证伪「灭屏前后 `suspend_stats/success` 差值」判据（`docs/evidence/20261115-0057-BG-21-pilot.md`，G1/G2/G3 全绿）；**官方口径暂不改**，先用复现数据（A4 的 BG-22 实验中 feature off 组）验证新口径「真熄屏 65s → `n/4=4/4` 且 C 段 `maxGap ≤1500ms`」再定案
- [ ] **BG-22 `displayId:19` 的 `SCREEN_BRIGHT_WAKE_LOCK` 定责与取舍** —— 定责已完成（B），**待真机验证 + 取舍决策**
  - **定责修正**：持锁者是 `system_server`（uid=1000 pid=2106），不是游戏自持；`WorkSource{10386 com.netease.onmyoji}` 只是「该 display 上 top app」的标签。同一时刻 `displayId:0` 有同形系统锁（标签 `com.ai.assistance.operit`）
  - 对「主屏能否被用户熄灭」：**不阻断**（超时看 `userActivity`，电源键走 `goToSleep`）→ 原先「假息屏」的担心是假象
  - 对「整机不休眠 / 熄屏后自己复亮」：**真阻断**（SCREEN_BRIGHT 计入 `mWakeLockSummary`，`mHoldingDisplaySuspendBlocker=true`）
  - 取舍结论：保留虚拟屏又不拿这把锁**无公开 API 可解**（改 `VIRTUAL_DISPLAY_FLAG` 无效、改 display power mode 需 system 权限）。唯一可行是主屏熄屏时对虚拟屏 `setSurface(null)` / `release()`，代价是游戏停渲 → **需用户点头**
  - 验证法：`input keyevent 26` 后连查 `dumpsys power | grep -E 'mWakefulness=|displayId:19'` 与 `cat /sys/power/wake_lock`（与 BG-21 一起做，省一次熄屏）
  - **本轮决策（用户，2026-11-15）**：先不改代码，先做基线实测（见 BG-21 预实验），拿到「有屏锁时 60s 的心跳 / 挂起计数」原始数据再决定是否采纳 `setSurface(null)`
  - 归属：B（定责已交付）→ 主 AI（决策）/ A（改代码，若采纳 setSurface 方案）
  - **2026-11-15 决策（用户）**：**采纳** `setSurface(null)`（主屏熄屏时对虚拟屏停渲），**默认关**；此前「暂不采纳／先不改代码」的表态作废；归属：写手 A4（续棒）
- [x] **BG-23 `--socket` 参数是假参数**（`openServer(String path)` 无视入参，恒 bind `ABSTRACT_NAME`）
  - 后果：① 换个 socket 名起第二实例必报 `Address already in use`；② `sFileSocket` 恒 false，`chmod666` 与文件 socket 分支是死代码
  - 归属：A3（写手位第 3 棒）；验收：`--socket x.a --cmd ping` 与 `--socket x.b --cmd ping` 可并存；不传时行为与现在一致
  - 关闭依据：PR #12 → `507574e`；实测 `oas.a` 与 `oas.b` 可并存、同名报 `Address already in use`；API 35 的 `LocalServerSocket` 只有 `(String)` / `(FileDescriptor)`，文件 socket 路线不可行（同 `docs/BACKGROUND.md` §结论 4）
- [ ] **BG-24 BG-19 的 D 段未做**：唤醒 + 定向点击（默认关），并验真实虚拟屏下 `frames` 是否递增
  - 现状 `frames` 判据只能靠 `displayId=-1` 跑成 `n/a`，等于没验「画面在动」
  - 归属：A（后续棒次）；前置：BG-22 的 `setSurface` 取舍先定，否则熄屏即停渲
- [ ] **BG-25 会话分组无法由 AI 设定，直改数据库会被 Room 写回**（流程/工具缺陷）
  - 现象：`chat_with_agent` 新建会话默认落「子任务」；想改到「OAS安卓端适配」只能靠 UI 手工操作
  - 已试过并失败：设备无 `sqlite3`；proot python3 + sqlite 3.45.1 直改 `chats."group"`（先 `chmod 666` 三件套）→ 当场 `integrity_check=ok`、汇总正确，但 App 运行时把内存旧行整行写回，杀进程重启仍回退（`None 1 / OAS安卓端适配 9 / 子任务 3`）
  - 现状处置（用户决策 2026-11-15）：**不追分组**，靠 `OAS-<角色><序号> <任务>` 标题前缀识别接力会话；需归组时由用户手动移动
  - 归属：工具侧限制（非本项目代码问题）；若 Operit 后续提供设置分组的 API，再回来关掉这条

- [x] **BG-32 长时挂机没有可复现的检测手段**（工具链路已真机验证，**正式 14 分钟真熄屏长跑 2026-11-18 22:46–23:00 已跑完 = PASS**）
  - 交付：`tools/hang_check.sh`（现 776 行，写手 A5 实现；D 三轮 4-eyes 均 PASS，最新 2026-11-17 `20fa1a1`）
  - 形态：Android root shell（toybox `sh`），`start` / `status` / `stop` / `help`；只读 `/proc`、`/sys/power/wake_lock`、`dumpsys`；不改系统设置、不装应用、不注册自启动；自己不建屏、不拉游戏
  - 每拍 15 列（`|` 分隔）：`ts|awake|ndisp|did|dpid|djiff|gpid|gjiff|sfjiff|wl|load1|memfree|frames|dstate|gstate`
  - 判定：样本<3 或 <60s → 「样本太短」；daemon/游戏 有样本 pid=0 → FAIL；虚拟屏=0 → FAIL；`D`/`T` 状态样本 ≥25% → FAIL（疑似 cgroup freezer 冻住）；帧数采到但无增长 → FAIL；CSV 列错位 → FAIL；否则 PASS（CPU 全无增长记 WARN）
  - 防坑（本轮评审逼出来的）：kill 前用 `/proc/<pid>/cmdline` 校验身份（防 pid 复用误杀）、stop 后清 `sampler.pid`（幂等）、`wl` 剔 `|` 防列错位、awk 用 `app[_]process` 写法防自我命中
  - 已验证：阴性对照（无 daemon/游戏/虚拟屏 → FAIL 且逐项点名）、陈旧 pidfile 不误杀（`sleep 300` 存活）、重复 stop 幂等、`sh -n`/`bash -n` 通过
  - **已知限制**（不阻塞，来自 D 的 nits）：① 游戏若跑在分身子进程（`pkg:xxx`），`pidof` 精确名取不到 → 会以 FAIL 形式暴露（不是假 PASS），必要时加 `ps` 前缀兜底；② 若将来 daemon 改用 `--nice-name`，cmdline 会被改写成单一名字 → 身份校验全部失败、全样本判 FAIL；③ 小时级真实长跑的 PASS 路径尚未跑过
  - 用法：`su -c 'sh tools/hang_check.sh start'` → 锁屏挂机 → `su -c 'sh tools/hang_check.sh stop'`
  - **2026-11-17 增量（PR #29 / #30 / #31，main = `20fa1a1`）**：
    - **frames 真通路**：`--cmd` 是假通路（本进程 `new SocketServer` 就地 dispatch，`DisplayEngine` 空表 → 恒回 `no such display`，上一轮 47.8h 长跑 819 次 100% `n/a` 的真因）→ 新增 `--connect <抽象名>`（`LocalSocket` ABSTRACT）；socket 超时统一 **2000ms**（对齐 `DisplayServer.rawCommand(cmd,2000)`，且必须 < 5s 采样间隔）
    - **心跳快路**：读 daemon 写的 `keepalive_hb.jsonl`（末行 `ts`≤5s 且 `displayId`、`pid` 与当前 daemon 一致才采信），否则回落 `--connect`
    - **硬超时自停** `OAS_MAX_DURATION`（默认 900s，0=不限）+ `OAS_SELF_STOP=1` 让 `do_stop` 跳过 kill 段（防自停杀父进程、留半行 CSV → `badcols` 假 FAIL）
    - **真机坑（已修）**：Android `/system/bin/sh` 是 mksh，**算术 32 位**；`hts/1000`（13 位 ms）先被截成负数，`age≈1.79e9`，快路恒不命中。改为 `${#hts}` 校 13 位 + `hsec=${hts%???}` 字符串截秒 —— 以后任何 13 位毫秒都不能进 `$(( ))`
    - **已验证（亮屏不熄屏冒烟，两轮）**：① 3 分钟轮 `frames 505→5289` 递增但**快路 0 命中**（正是它暴露了 32 位问题）；② 90s 轮 `frames 355→2474`、**每个采样拍都出数**（快路生效，节流仅 3 拍）；两轮自停都正常、CSV 恒 15 列。证据 `docs/evidence/20261117-2339-BG-32-frames-smoke.md`、`docs/evidence/20261117-2344-BG-32-hbframes-smoke.md`
    - **仍待**：正式 14 分钟真熄屏长跑（A 前台 120s + B 回桌面 60s + C 熄屏 600s + D 唤醒点击 15s）= PASS 路径唯一验收口径；「首拍 pid=0 即 FAIL」是否放宽为前置启动期豁免，等长跑数据再定（不提前动判据）
  - **2026-11-18 增量（前置搭建实测，证据 `docs/evidence/20261118-1520-BG-32-p0a-precondition.md`）**：载体按文档序列搭起来了（daemon `21114`、虚拟屏 `oas` = displayId `38`、游戏拉上 38），但**长跑仍不能开**：
    - ①游戏停在「客户端版本已更新，需下载额外资源 **27.7MB**，建议 wifi」静态弹窗（grab 转图读出；本机无 Wi‑Fi、默认 `MOBILE NR`）→ 画面不动，`frames` 冻在 544（292→544 后无增长；`grab` 三次同帧 `mean=126.39`、`blackRatio=0.0000`）→ 冻结是**结果**，不是出帧通路坏
    - ②display 38 上游戏 `Task{#933}` = `visible=false visibleRequested=false`、`mLastPausedActivity=.Client`、`mCurrentFocus=null`；三次输入探针（`tap 800 530` / `keyevent 4` / `tap 640 120`）均无像素变化、`frames` 恒 544 → **`input -d 38` 未投递**，D 段「唤醒 + 定向点击」**当前不可验** → 见 **BG-34**
    - 本轮**未熄屏、未跑 `hang_check start`、未点「确定」**（27.7MB 走移动数据，需用户点头）
  - **2026-11-18 增量（正式长跑 PASS，证据 `docs/evidence/20261118-2300-BG-32-p0a-longrun.md`）**：22:46:11 `start` → 23:00:24 `stop`，四段按 121/60/600/15s 走完（`A_start 22:46:17 … phases_done 22:59:33`）
    - 报告：样本 135 / 846s / 自停否 / 采样最大间隔 7s / 虚拟屏 1（displayId 43）/ 非 Awake 94/135（69%）/ daemon 26738→26738（CPU +1623）/ 游戏 26808→26808（CPU +14648）/ D-T 冻结 0 样本 / 帧数 **603→7435（+6832）** / CSV 恒 15 列 → **判定: PASS**
    - **判据纠正（勿再误判）**：`stop` 报告的样本数天然低于「理论拍数」——846s÷135=6.27s/拍，单拍串行跑多条 `dumpsys` 已超设定的 5s 间隔；「节流跳过 108 拍」只是 **frames 列**按每 5 拍走一次 app 通道，不是丢样本。BACKLOG 第 135 行官方口径**没有样本数下限**，派单时写的「样本≥168」是把 846/5≈169 误当应落盘数，属伪判据，已作废
    - 执行人 A6；收工按纪律走「确认铃响 → 亮屏 → 拉 Operit 前台」：**960s 完成铃 = 哑铃（该实例未触发，`USAGE_ALARM state:started` 计数 0、无 23:01 `requestAudioFocus` 记录）**，另设 60s 对照铃于 23:03:09 真响（`TimerKlaxon` + `USAGE_ALARM` started=1 + Clock CPU 33852→37277）→ `SET_TIMER` 通路本身正常，但**完成铃不可依赖，下次收工改用「双计时器 + 到点前 1 分钟人工确认」**
    - ~~未验（BG-34 阻塞）~~ **部分已由 BG-34 结案**：`input -d` 的 motion 可投递（`TouchStatesByDisplay` 命中该窗口、`firstDownTimeInTarget` 非零，见 D-020）；仍缺的是「点击后画面变化」的可观测判据（`frames` / 整帧 md5 已废，见 `A7-step1-observable.md` §结论②）
  - 归属：A5（代码）/ D（评审）/ 主 AI（签发）/ 用户（真机长跑配合）

## 七、新需求立项（P1，先立项再排期）

- [x] **BG-35 App 内实时预览虚拟屏（in-app live preview）** —— 2026-11-18 立项；**C-2 已结案：代码 PR #40 = `a531ba4` + 缺陷修复 PR #44 = `e8b2a81`，真机四条口径全 PASS（2026-11-18 22:35）**；C-1 / C-3 未开（C-1 押后，见本条末）
  - **来源**：用户 2026-11-18 提供 `https://github.com/Shinarin/ALAS-AOS` + 内嵌虚拟屏截图，明确「这个项目就可以直接在软件里显示虚拟屏」；计划模式拍板口径 **q1=(b)「要 OAS 也能在 App 里内嵌实时预览」**
  - **现状实查（2026-11-18，main = `e4d3e3e`）**：`app/src/main` 全 28 个文件 grep `SurfaceView|TextureView|SurfaceTexture|ImageReader` **命中 0** → App 内**零**预览能力；当前唯一出图路径是 daemon `grab` → raw → 转 PNG（离线单帧，不是实时）
  - **已有基础**：daemon 侧 `ImageReader.newInstance(w,h,RGBA_8888,3)` 早已在跑（`poc/displayserver/.../DisplayEngine.java:100-101`），`grab` 就在读它 → **预览不需要重建捕获通路**，只缺「帧 → App → 显示」这一段
  - **调研文档**：`docs/research/20261118-inapp-virtualdisplay-preview.md`（ALAS-AOS 通路 / AOSP 七 flag 语义与强制前置 / 注入路径差异 / 许可证 / 未核到清单）
  - **与 BG-34 的关系**：BG-34 是「能不能操作」（不可触 + activity PAUSED），BG-35 是「能不能看见」。两者共享 flags 面，但**验收口径独立**，任一通过不代表另一个通过，不得互相勾掉
  - **四条验收口径（立项即锁定，改动须用户点头）**：
    1. App 内预览区显示 `oas` 虚拟屏，**肉眼可见画面在动**
    2. 预览期间**主屏可正常使用**，不掉帧、不黑屏
    3. 预览更新时 daemon `stats` 的 **`frames` 单调增长**
    4. **不引入开机自启**、不改分辨率/系统设置；退出预览＝停渲染线程 + 清临时 raw，**不销毁任何虚拟屏**（2026-11-18 用户批准修正。原写「收工 `DisplayInfo{"oas"` 归 0」是照 C-2 早期 `mirror` 方案（会自建屏）写的；现实现只用 `grab` 抓现有画面、**不自建屏**，照原口径会在用户挂机时点开预览再关掉即 destroy 掉挂机屏 —— 事故级，故改）
  - **归途**：主 AI 立项/验收 → 写手实现（唯一代码位 A6）→ D 4-eyes 评审 → 真机验收（熄屏类须用户定时点、收工先确认铃响再亮屏再拉 Operit 前台）
  - **排期候选（主 AI 建议，未拍板）**：**C-1** 只改 flags 重打 jar（判据：`input -d <id> tap` 让 `frames` 变化且 `mCurrentFocus` 非 null）→ **C-2** App 内预览（判据＝上面四条）→ **C-3** 预览与主屏共存调优（含与 BG-22 `setSurface(null)` 的冲突：空 Surface 即 `STATE_OFF`，预览中不可停渲）；每项一个 PR，不合并铺开
  - **约束**：ALAS-AOS 为 **AGPL-3.0**，**只按 AOSP 常量名自行实现，不移植其任何文件**；flag 数值一律写常量名，不写魔数（D 报的 `0x1fd47` 是推算且与按位累加不符）
  - **2026-11-18 增量（C-2 落地，PR #40 = `a531ba4`）**：
  - 实现：**不复用 `mirror`**（`SocketServer.cmdMirror` 硬编码 `Thread.sleep(1200)` + 每帧建屏/销毁），改「daemon `grab` 写 raw → App `Bitmap` → `SurfaceView` + `lockCanvas`」；5fps、单帧 1280×720×4 = 3,686,400 B；预览**默认关**、手动点开；`server.jar` 全程保持 **29253 B**（未重打、未动 flags）
  - 新增文件：`preview/PreviewFrameSource.kt`（取帧 + RGBA→Bitmap 解码，buffer 复用、`rowStride` 校验）、`preview/PreviewRenderer.kt`（渲染线程 + 代际校验 + Bitmap 复用）、`preview/PreviewSession.kt`（屏/释放复核工具，当前无调用方）、`MainActivity` 的 `PreviewSection`
  - 4-eyes 两轮（D2）：首轮 **CHANGES 4 条阻断** → 修复三笔（`461db0a` 守卫 / `7ed6a2e` 代际+buffer+stride / `3a518c3` 退出不销毁屏）→ 二轮 **PASS**
  - 阻断里有一条**事故级**：`onDispose` 无条件 `releaseAll()` → 用户挂机时点开预览再退出即 destroy 掉挂机屏。已改为「预览只读不建屏，退出只停渲染 + 清临时 raw」
  - 构建证据：`assembleDebug` rc=0；`app-debug.apk` = 48,583,631 B
  - **真机验收（已跑完）**：2026-11-18 21:08–21:14 首轮 **3 过 1 挂**（口径④「清临时 raw」挂：回显恒 `0`、raw 落成 `preview/preview/` 嵌套）→ PR #44 修复（清目录改 canonical 路径 + `stop()` 先置空再 `join(4500)` 且挪 IO）→ 22:25–22:35 复验**口径④ PASS**：回显「清临时文件 **3 个**」、`cache/preview` 关后 `total 0`（含旧嵌套目录一并清掉）、`oas` 屏 displayId 42 未销毁、daemon 未停。证据 `docs/evidence/20261118-2235-BG-35-c2-recheck.md`
  - **观测口径修正**：判「屏还在不在」不能直接拿 `dumpsys display | grep -c 'DisplayInfo{"oas"'` 跟 1 比 —— 运行期实测为 **2**（同一屏打印 `mBaseDisplayInfo` + `mOverrideDisplayInfo` 两行），**按 displayId 去重后才是 1**；清场后应为 0
  - **未开**：C-1（flags 重打 jar，**押后**且必须从头重做 —— 上一棒越线做过已整体回滚，未评审未合并）、C-3（预览与主屏共存，含与 BG-22 `setSurface(null)` 的冲突）
- 归属：主 AI（立项/排期/验收）→ 写手（实现）→ D（评审）

- [ ] **BG-51 本地模型可行性评估**：手机空闲内存仅 ~0.5 GB（1.5B Q4 需 ≥1.2 GB）；NPU 走 NNAPI 对 LLM 算子覆盖差、APU 需厂商栈。**触发/做法**：先用 OCR（CNN）开 `useNnapi` 测一次，再决定是否评估 LLM
- [ ] **BG-52 OAS App UI 主题化（和风）+ 图标**：配色（墨底/朱红/金）、明朝体（开源思源宋体/霞鹜文楷）、自适应图标三套尺寸；**图标版权**：官方角色形象不可入库，走"描述性提示词生成原创 和风Q版"或本地 `.gitignore` 覆盖。**触发**：功能主线稳定后
  - 恢复说明：2026-11-27 立单（分支 `docs/backlog-5-todos`/`73c3b24`），**未开 PR 即换棒、从未进 main**；2026-12-06 从该分支找回原文字，编号保持 BG-48~52（补上编号空洞）

## 八、L2 引擎接入（P0）

- [x] **BG-64 L2 验收① 虚拟屏最小闭环（2026-12-10 达成，v3）**：建屏 → grab → det&rec → `input -d tap` → 第二帧 ROI 复核，全链真机跑通
  - 结果（三项判据齐全）：`blank_roi=0.0`（点留白不变色＝反例成立）、`roi_diff=149.68` 且 `px 白→[0,0,255]红`（正例成立）、`match="target"`（OCR 读 `1/34` → 数字子序列命中 `1234`，**非** `results[0]` 兜底）；settle 630/grab 39/ocr 780/tap 105 ms；证据 `docs/evidence/20261210-2103-L2-loop-first-run.md`
  - 靶子从「整屏可点」改为**正中 360×200 方块**：v1 整屏可点时 `roi_diff` 只能证「点到了屏」，任意坐标都变色，反例不可构造（假阳性）
  - 踩坑三条：① 同包同 `taskAffinity` 让 `am start` 指定 display 失效、Activity 落回主屏（帧差恒 0）；② XML 注释里不能写 `--`；③ `dumpsys window|grep mCurrentFocus` 看不见虚拟屏，改用「两帧相同＝就绪」
  - 已清 `ENV_DISPLAY_ID`：`loop_probe` 的 `finally` 里 `os.environ.pop`（否则后续调用指向已销毁的 display）
  - **余项**：① 靶子是自建界面，**阴阳师真实画面未验**（BG-43）；② OCR 仍错读（`1234`→`1/34`，0.703）；③ 只跑了 n=1，未做多轮/连点/长按/滑动；④ ~~探针使自检变长（BG-44）~~ → **已由 BG-44 解决**（默认档跳重探针）
- [x] **BG-65 `tools/teardown.sh` 清不到 `oas-daemon.log`**（**2026-12-10 已修**：`TMP_PATTERN` 由 `/data/local/tmp/oas_*` 改为 `oas*`；反证：造 `oas-daemon.log` + 3 个 `oas_*.log` 后跑 teardown → 残留 **0**）
  - 原缺口：下划线通配匹配不到连字符文件名（上轮实测残留 367 B）
- [ ] **BG-66 `loop_probe` 三处 nit（PR #94 第 2 轮 🟢#1/#2/#3）**
  - ① settle 段里 `ms_grab` **赋值两次**（第一次是死存储），读者会误以为 settle 耗时算进了 `grab`
  - ② settle 超时**没有标志位**：输出只有 `ms.settle`，缺 `settled: bool`；而「稳了 630 ms」与「等满 3000 ms」正是必须区分的情形（带动画的界面会走后者）
  - ③ `_digits`/`_is_subseq` 判据与靶子**强绑定**（`1234` 数字子序列、≥3 位）：换到游戏画面会把 `12:34`/`123`/`234` 误判成命中。本探针只跑靶子所以安全，但**适用范围没写进文档**，照这个思路测真实界面会直接踩
  - 归属：主 AI；必审（改 `app/src/main/python/android_entry.py`）；用户 2026-12-10 裁定「不修，记录」
- [x] **BG-40 OAS OCR 在 APK 内跑通（ppocronnx shim + onnxruntime AAR）**
  - 现状：**已完成（rec）**——真机 APK 内首跑 `ok`，`text=123 score=0.9958`、174.4 ms（n=1，D-018 不作结论）；证据 `docs/evidence/20261125-0832-BG-40-OCR-in-APK-first-run.md`（已入库）；⚠ det 未做（Full/Quantity → BG-41）、NNAPI 未测
  - 动作：① 写 `ppocronnx` shim（`app/src/main/python/ppocronnx/`，接口与上游一致，OAS 代码零改动）；② Kotlin `OcrRuntime.kt`（`OrtSession` 封装，支持 CPU / NNAPI 切换）；③ 模型 `ch_PP-OCRv2_rec_infer.onnx`（8,361,244 B）+ 字典（6,623 字）入 `assets/`；④ `THIRD_PARTY_NOTICES` 加 ppocr-onnx（Apache-2.0）
  - 验收：`BaseCor.ocr_single_line()` 在 APK 内对一张 ROI 返回非空文本且不抛异常；证据落 `docs/evidence/`
  - 归属：主 AI；必审（改 app/）
- [x] **BG-41 OCR det：det 链路在 APK 内跑通（模块级 Full/Quantity 待解禁 `module/ocr/**`）**：两条替代路——纯 numpy unclip / 矩形框近似；验收：`detect_and_ocr` 整屏返回非空且不抛 `NotImplementedError`；归属：主 AI，必审（改 app/）
  - **限定**：勾选只代表 **shim 层链路**可用；`build.gradle` 仍 `exclude 'module/ocr/**'`（实测 `app.imy` 内 `module/ocr/` = 0、`ppocronnx/` = 13），那 58 个对象的模块级实现**尚未进包**，解禁后才谈「58 对象可用」。
  - **已装机跑通（2026-11-26 15:12，证据 `docs/evidence/20261126-1512-BG-41-det-in-APK-first-run.md`）**：`OAS_DET {"ok":true,"n":2,"ms":4106.7}`，两行各一框、识别 `HELLO23`/`AS OCRTEST`（0.82/0.78）；rec 回归正常（`123`/0.9958）。真机暴露并修掉「相对导入 beyond top-level」（Chaquopy 下须绝对导入）。**未覆盖**：阴阳师真实界面、竖排/深色背景、`thr`/外扩网格；首跑 4.1s 不作性能结论（D-018）。
  - 第一版已写（2026-11-25，待评审+装机）：`app/src/main/python/ppocronnx/det/predict_det.py`（纯 numpy DB 后处理，矩形近似 unclip，`limit_side=960/thr=0.3/外扩15%/max_boxes=20`）+ Kotlin `OcrRuntime.runDet/isDetReady`（det 会话独立，失败不影响 rec）+ `TextSystem.detect_and_ocr` 接线（返回 `BoxedResult`，box 为 4 角点，`drop_score` 默认 0.5）；det 模型入 `assets/ocr/`（2,432,880 B）；`THIRD_PARTY_NOTICES` 已补。**未装机验证**。
  - 进展（2026-11-25 spike，证据 `docs/evidence/20261125-2325-BG-41-det-spike-numpy-db.md`）：**可行性成立**——无 cv2/pyclipper/scipy，纯 numpy（4x 降采样 BFS 连通域 + 矩形外扩 15% 近似 unclip）跑通 det→裁剪→rec；真实中文界面 0.88–1.00；det 382ms + 25 框 rec 981ms ≈ 1.4s/整屏（n=1，D-018 不作结论）。建议第一版用矩形近似 + `max_boxes=20`、`thr=0.3`；多边形 unclip 后置。
- [ ] **BG-42 OCR 提速定标（n≥5 取中位数，D-018）**：`FloatBuffer`/直接内存替代 numpy→Java `FloatArray` 逐元素转换（第一优先）；另测 release 构建、预热；真机 174.4 vs proot 66–68 ms
  - **2026-12-05 主因已解**：`list→FloatArray` 逐元素转换是主因（同进程 A/B：`convert` 2,781 → `convert_bytes` 1.4 ms，识别结果逐字一致）。端到端**分工况**：热跑 **209.9 ms**（n=4）；真首跑 **1,858.8 ms**（n=5，≈2.2×；探针已把 legacy 对照移到 5 跑之后，第一批 514–594 的「冷启」因预热污染已作废）；旧基准 4,104.2 ms（n=5）。**余**：静置复测（`TODO(未核)`）、release/预热、跨设备；探针变慢见 BG-44。
  - **待查（未解释）**：`rec` 段 228.6 → 77.7 ms（≈3×），本单未改 rec 路径；可能来自 #76 的出向编组拆分或设备差异，下次动 OCR 时顺手区分证据 `docs/evidence/20261205-2326-BG-42-bytes-channel.md`
  - 定标已做（2026-11-26 16:22，n=5 全冷启，证据 `docs/evidence/20261126-1622-BG-42-ocr-det-n5-timing.md`）：rec **132.3ms**（131.0–137.7，极稳）；det 端到端 **4104.2ms**（4047–4656）——**不是首跑开销**，而是每次调用常态。结论：**BG-42 升为 A（解禁 module/ocr/**）的前置条件**；下一步先给 det_probe 加分段计时分离 marshal / runDet / 后处理。
  - 分段计时（2026-11-26 16:33，n=3，证据 `docs/evidence/20261126-1633-BG-42-det-segment-timing.md`）：**pre 7.3 / marshal 18.0 / run 4015.3 / post 302.7 / rec 228.6 ms**。**口径**：`marshal` 仅 `tolist()`（纯 Python，不出语言边界）；`run` 段 = **跨语言编组 + ORT 推理，二者未分离** → 只能确定量级（编组+推理 ~4.0 s，占 87.6%（分母为中位数）），**不能断言「FloatBuffer 被证伪」或「真凶是 ORT」**。**下一步先做 32×32 极小输入分离**：run 仍 ~3 s ⇒ 编组/固定开销（FloatBuffer 重新为第一优先）；随尺寸明显降 ⇒ 算子（再试 threads / NNAPI / 降 `limit_side`）。post 300 ms 另行向量化。
  - **更新（2026-12-03）**：已加 `convertOnly` 把输入侧编组单独计时——**转换 ≈2.8–3.2 s（≈18 µs/元素，n=2）**，为第一优先项；`run` 仍含一次转换，ORT 约 0.6–2.1 s（只到量级）。证据 `docs/evidence/20261128-0151-BG-42-det-seg-timing.md`。**更正（2026-12-05）**：这个「0.6–2.1 s」是相减推算，已被直接测量推翻——`run` 热 122.7 / 冷 404.4 ms，见 `20261205-2326-BG-42-bytes-channel.md`。
- [x] **BG-43 真实阴阳师界面复验 OCR**（**2026-12-10 于 APK 内跑通**，只截图**零点击**）
  - 结果：登录/连接界面识别到 `用户` **0.9958**、`在连接服务器` **0.9974**、`0.0.647` 0.7681；`settled=true`，settle 1,799 / grab 28.6 / ocr 1,569 ms（含 TextSystem 首建）；证据 `docs/evidence/20261210-2308-BG-43-game-ocr-in-apk.md`
  - 意义（只陈述本次能支撑的）：**登录/连接页的短中文可稳定识别**——2 条 ≥0.99、`settled=true`。**不同样本分数不可横比**（rec 分数是逐字符概率均值，对字号/长度/背景敏感）；**游戏内小字（BG-43 原命题）仍属未验**
  - 入口：完整档 + 哨兵 `files/oas/probe_game`（会启动游戏，不进日常自检）；**哨兵不自动删**
  - **余项**：① 只验识别未验点击（真账号点击有副作用；耦合已在 BG-64 验）；② 画面是登录/连接中，**游戏内主界面（庭院）未验**；③ n=1；④ 单分辨率未验
- [x] **BG-44 `SelfCheck` OCR probe 加开关**（**2026-12-10 完成**：`runAll(context, full=false)`，三项重探针（det 6 次/设备矩阵/闭环）包进 `if (full)`；默认档实测 `OAS_DET=0 OAS_DEV=0 OAS_LOOP=0 OAS_OCR=1`，完整档 `1/6/1/1`——证据 `docs/evidence/20261210-2226-BG-44-probe-switch.md`）
  - 触发：自检页「完整探针」按钮，或哨兵文件 `files/oas/probe_full`（脚本化用；**不会自动删**）
  - 余：完整档仍串行在同一协程、无进度条；报告不区分条目来源
- [ ] **BG-67 PR #96 遗留五条（检查表第 5 项 ⚠，用户裁定「不修只记录」）**
  - ① 旧证据 `docs/evidence/20261210-2103-…:101` 的复现没跟上分档：默认档已不跑 `loop_probe`，`grep OAS_LOOP … | tail -1` 现在**必然空**，照做的人会误判「闭环回归」。同类第三次（前两次：#92 分段打印、#89 legacy 位置）
  - ② 哨兵**只读不消费**（`probe_full` 与 `probe_game` 同病）：`isFull` 读了不删，忘了删就之后每次自检都跑重探针，把本单省下的开销又还回去 → 一次性语义（读后 `delete()`）或报告里插一条「本次为完整档」
  - ③ `TMP_PATTERN=oas*` 放宽后也匹配**目录**：`rm -f` 不删目录、⑧ 的 `ls -d` 计数会把目录算成残留 → 将来出现 `oas_cache/` 就会假 FAIL；应 `rm -rf` + `find -maxdepth 1 -name 'oas*' -type f`
  - ④ `SD_PATTERN="/sdcard/oas_*"` 仍是下划线：BG-65 的根因就是「下划线/连字符命名不一致」，需查 `/sdcard/oas-*` 是否存在；`AGENTS §5` 宜改为「oas 前缀（下划线/连字符都算）」
  - ⑤ BG-64 余项④ 的旧账已在本次就地销掉（原文见上）
  - 归属：主 AI；①⑤ 抽审（纯 docs）、②③④ 必审（`app/` + `tools/teardown.sh` + `AGENTS.md`）
- [ ] **BG-69 `tools/teardown.sh` 不停自家 app 进程**：§5 只要求「停 daemon 与游戏」，脚本就只做这些 → 收工后 `org.onmyoji.oas.android` 仍存活（实测 `app=2`），python 运行时继续占内存
  - 本轮处理：手工 `am force-stop org.onmyoji.oas.android` 后才归 0
  - 方向：teardown 末尾加停本包；或在 §5 明写「app 不要求停」
  - 归属：主 AI；必审（改 `tools/teardown.sh` 或 `AGENTS.md §5`）
- [ ] **BG-68 evidence 里的复现命令没人校验，已经错了三次**：`docs/evidence/*.md` 的 ```sh 块靠作者自觉维护，改了实现（分段打印 #92、legacy 挪位 #89、探针分档 #96）后旧命令就静默失效——#96 之后默认档已不跑 `loop_probe`，而 `20261210-2103-…` 里仍是 `grep OAS_LOOP | tail -1`，照做必空
  - 方向：给 `tools/gate.sh` 加一项 `--static` 检查——抽出 evidence 里 ```sh 块的命令，做**存在性/形态**校验（命令名在当前树里找得到、引用的 `tools/*.sh` 存在、提到 `OAS_*` 标签的必须在 `SelfCheck.kt`/`android_entry.py` 里有对应 `Log` 调用）；不真跑（真跑要设备）
  - 反例判据：故意把某条 `grep OAS_LOOP` 改成一个已不存在的标签，gate 必须 FAIL；改回则 PASS
  - 归属：主 AI；必审（改 `tools/gate.sh`）
  - **进度（2026-12-11）**：已落 `[S3]`（孤儿补丁：实跑 `fetch_vendor --check` 要求列出每个补丁）与 `[S4]`（工具自测：占位符必须非零退出）；**仍余**「命令里引用的 `OAS_*` 标签在源码中存在」这类符号级校验，以及 evidence ```sh 块的形态检查
