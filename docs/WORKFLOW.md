# 协作与 Git 流程（本项目实际执行的版本）

> 目的：让「多个 AI 会话 + 用户」协作时有和正规项目组一样的纪律：分支隔离、小步提交、
> 构建门禁、代码评审、可回滚、证据留痕。所有会话开工前先读这篇。

## 1. 角色与边界

> ⚠ **2026-11-23 起角色已合并（D-026）**：取消写手 / 文档位 / 交接包位，仓库所有文件由主 AI 写并提交；只保留 1 个只读审查位（旧称 `OAS-D2`，现称「唯一审查对话」）。本节为历史口径（原岗位表已删，见 `git log -p -- docs/WORKFLOW.md`）；其余章节里残留的「写手/A」按 D-027 读作「主 AI」，判活一律看 `AGENTS.md §1`。

**会话命名与分组**：本项目（OAS 适配安卓端）的**所有**子 AI 会话——包括每一棒继任写手 A2/A3/…——**一律放在已有分组「OAS安卓端适配」里，不新建分组**；标题统一为 `OAS-<角色><序号> <具体任务>`，例如 `OAS-A3 写手（BG-23 --socket 真参数）`。新会话建完**必须立刻改名**——自动生成的标题（如 `KbRun心跳报告分段统计改造`）等于没命名，接力时找不回是谁。

**已知限制：分组无法由 AI 设定（2026-11-15 实测）**

- 工具侧没有「设置会话分组」的能力，`chat_with_agent` 新建的会话默认落在「子任务」分组。
- 设备上**没有 `sqlite3`**；用 proot 的 python3 直改 Room 库（`/data/data/com.ai.assistance.operit/databases/app_database`，列名 `chats."group"`）当场能改成功（`integrity_check=ok`、分组汇总正确），但 **App 运行中会被内存里的旧行整行写回**，杀掉进程重启也一样（实测回退成 `None 1 / OAS安卓端适配 9 / 子任务 3`）。
- 所以约定：**靠 `OAS-<角色><序号> <任务>` 标题前缀识别接力会话**，用 `extended_chat:list_chats` 按标题筛；分组只作人眼分类，要归组只能由用户手动操作。见 `docs/BACKLOG.md` BG-25。

**写手接力（relay）：位置可以换人，但不能并行**

并行写同一套代码与「一个会话从 0 写到底」是两个极端，都错：

- **并行错的理由**：强依赖任务不适合多 agent 并行（Anthropic 在 multi-agent 研究里明确点出这一点，Cognition 更直接反对多 agent 共写同一代码库）。对本项目更硬的理由是物理的——**所有会话共用同一个工作区目录 = 同一个 `.git`**，两个写手同时切分支/提交会互相踩；即便分支隔离，两边改同一批文件也只会产出「编译过但语义冲突」的结果，评审成本高于串行收益。
- **一个会话写到底也错**：上下文长到后段会退化——实测表现是**被输出上限反复截断**（A 到 97% 时每轮只剩 `[Empty]`）、开始忘纪律、把已推翻的结论又写回去。

正确姿势是**接力**：每完成一个**可验证的小目标**就 `commit + push` 收尾、换棒给下一个会话。

**交棒阈值 = 上下文压缩是否即将触发，不是一个拍脑袋的 token 数。** 本机对话模型的实测配置（`operit_editor:get_context_summary_config`，function=`CHAT`）是：`context_length=256`（256K 词元）、`summary_token_threshold=0.7`、`enable_summary=true`、`enable_summary_by_message_count=true`（20 条）。也就是说：

- 阈值 = **256K × 0.7 ≈ 179K 词元**，或消息条数先到 20 条触发总结；
- **压缩一旦发生，写手就丢了前半棒的关键约束**（本项目实测：A 在上下文近满时每轮只剩 `[Empty]`、开始忘纪律、准备删掉实测存在的 `OmanHansManager`）；
- 所以判据是**「接近触发压缩 / 已经触发过一次压缩」就交棒**，而不是「感觉还早，再写两个任务吧」；
- 每棒开工前主 AI 记下当前 `inputTokens`，接近 179K（或已触发一次总结）即按下面三步换棒。

**交棒三信号**（不需要懂代码也能判断）：

1. 磁盘上有新 commit 且 `git status --porcelain` 为空 —— 说明一个可验证的小目标已经落地；
2. 该会话已连续被输出上限截断 ≥ 2 次 —— 单棒产出到极限；
3. 上下文接近压缩阈值（256K × 0.7 ≈ 179K，或消息数到 20 条）、已经触发过一次总结，或开始重复问同一件事、忘记已定纪律。

**交接固定三步**（缺一不可）：

1. **主 AI**：`git add <明确文件列表>` → `commit` → `push`，回执一行 = 新 sha + 本轮验证结果（编译/gate/真机）+ 未做项；
2. **交接包 E**（`OAS-E1 交接包`）：写一份**七要素交接包**到 `docs/handoff/YYYYMMDD-HHMM-<BG 号>-<slug>.md`（模板见 `docs/handoff/README.md`）：
   `当前任务目标（含验收口径）/ 已完成（只写验证过的）/ 当前断点 / 关键约束 / **排除记录（已试过、不要再试）** / 当前故障 / **启动动作**`；
   **主 AI** 只做两件事：按下面两条判据**验收**（不合格打回 E 重写，不自己动笔），通过后在 `docs/HANDOFF.md §十二 接力点` 留一行指针（分支、sha、写手会话、交接包路径）；
3. **主 AI**：在新会话里**只给交接包路径 + 纪律摘要**，不贴历史对话——把旧上下文整段搬过去等于换个人继续背同样的包袱。

**交接包合格判据只有两条**（写完自己当场验一遍再发）：
① 接手方能不能**直接执行第 7 节**、不需要回头问方向？
② 第 1 节验收口径里的那个值，**现在就能观察到**吗？
两条都「是」才能发；**为压字数删掉「排除记录」或「启动动作」是错的**——那两块正是省掉一次返工的东西。
（实测教训：BG-21 交接包第一版把 `cat /sys/power/suspend_stats/success` 写在 proot 终端里，接手方第一步必吃 `Permission denied`，即第 ① 条不合格。）

**交接期间的禁令**：换棒过程中不允许两个会话同时在同一个工作区操作 git；主 AI 在写手持有分支期间不切分支、不改代码目录。

**四眼原则（4-eyes）**：主 AI 写完不自审（唯一执行位）——由 D 按 §5 检查表独立出 APPROVE / REQUEST_CHANGES（旧称 PASS/FAIL），主 AI 只执行「按结论合并或打回」。

## 2. 分支模型（与「合并 ≠ 发布」）

> **评审顺序（C 模式，D-029）**：改完 → 开 **draft PR** → CI + 审查位出 **APPROVE（钉在 head sha）** → 转正式 PR → 用户签发 → squash 合并。未 APPROVE 不转正式、不合 main。

- `main` = **trunk（持续集成主线）**：必须始终可构建、`static-gate` 绿。
  **合进来 ≠ 发布**；验收状态看 tag。
- `feat/<主题>` / `fix/<主题>` / `docs/<主题>`：**短命分支**，一个任务一个，合完即删。
  禁止长期挂着的 PR——「等完美再合」是行业反模式 Stale Branches，会堆出集成悬崖。
- **tag = 发布标记**，用 SemVer：
  - `vX.Y.Z-bN` = 预发布（功能已合入，但发布门禁未过）
  - `vX.Y.Z` = 正式（发布门禁全过）
- 风险性改动优先做成「默认关」（ship dark）：只有显式触发才生效，
  这样合进 trunk 不改变默认行为（例：daemon 只由 `--ei keepalive 1` 这类 extra 拉起）。

## 3. 提交纪律

- **一次提交 = 一个能编译通过的小步**，不提交半成品（提交前必须 `./gradlew :app:assembleDebug` 通过）
- 提交信息用约定式前缀：
  - `feat(hb): daemon 新增 hb start/stop/status`
  - `fix(harness): 心跳断流判定改用 JSONL ts`
  - `test(keepalive): 四段验证落盘渐进报告`
  - `docs(process): 引入 git 流程`
  - `chore(build): server.jar 重编`
- 提交信息末尾带一行实测/构建信息，例如：
  `build: OK / APK md5 fa604011… / 48,891,504 B`
- **CI 比本地 `gate.sh` 多一条提交规范检查**（Conventional Commits）：用 `git rev-list --no-merges` 按**对象类型**豁免 merge（不看标题大小写，写 `merge …` 也安全），`Revert*` 文本豁免保留 → 普通提交必须合规；**本地 12 项 PASS 不代表这条过**。

## 4. 两层门禁（合并门禁 ≠ 发布门禁）

### 4.1 合并门禁（每次合入 main 必过；CI 服务端强制）

1. `bash tools/build_displayserver.sh` 无错（改了 Java 才需要）
2. `./gradlew :app:assembleDebug` → `BUILD SUCCESSFUL`，记下 APK 大小与 md5
3. `bash tools/gate.sh --static` → `GATE: PASS`（语法 + 硬约束 + AGP 版本）
4. CI 检查 **`static-gate` 绿**（main 分支保护强制，`enforce_admins` 打开，主 AI 也绕不过）
5. 提交信息符合 Conventional Commits

### 4.2 发布门禁（决定 tag 是 `-bN` 还是正式版）

1. 装机后 `--ei cv_selftest 1` → **32/32**（改了 cv 相关才需要）
2. 四段验证 **4/4** 且 C 段心跳空洞 **< 5000ms**（改了保活/心跳才需要）
3. 收尾干净：`am force-stop`、daemon 0 个、`*.raw` 删净、Operit 回前台
4. 结果写 `docs/evidence/YYYYMMDD-HHMM-<主题>.md`

**判定**：合并门禁不过 → 不许合入 main；发布门禁不过 → 只能打 `-bN` 预发布 tag，不许打正式版。

## 5. 评审方式（审查位出 APPROVE / REQUEST_CHANGES，主 AI 只执行）

**执行人**：审查位执行本检查表；主 AI 只按结论行动，不自评、不自批。
**锚点**：用 tag 或明确 sha，不用 `main...HEAD`（分支可能从同一提交切出，diff 会空）。
**术语**：`PASS` ≡ `APPROVE`、`CHANGES` ≡ `REQUEST_CHANGES`、`FAIL` ≡ `REQUEST_CHANGES`（AGENTS §1 沿用旧词，只此一处兼容）。

**固定检查表（逐条给 ✅/⚠ + 命令与输出；缺项视为未审）**
1. 范围：`git diff <锚点>..HEAD --stat` 与派单声明范围一致，无范围外改动
2. 硬约束：分辨率/dpi/开机自启/版本矩阵/`server.jar` 字节/构建方式（AGENTS §2）
3. 事实性：每条可验证声明（字节、行数、条数、路径、通道名、类名）都能被现查证实
4. 证据链：引用的 evidence/日志存在且支持结论；标「原文」的引文逐字（不得改写/折行/归一化）
5. 规则自洽：规则文件内部与跨文件无互相矛盾；失效条款已清或有历史标注
6. 上限与门禁：AGENTS ≤50 行/5120 B、PROGRESS ≤40 行/4096 B、DECISIONS **新增条目** ≤300 B（存量超标已标「历史超标」，见 D-031）；`gate.sh --static` = PASS
7. 越线：未碰不该碰的；未把 sha/PR 号写死进 PROGRESS（D-013/D-017）；只读位未动仓库（D-024）
8. 复活检查：未把已删/已废弃之物当现存来写（文件、包、分支、岗位）

**结论三态（对齐 GitHub 原生语义，出处 §11）**

| 结论 | 何时给 | 阻断合并 |
|---|---|---|
| `APPROVE` | 1–8 全 ✅；可同时附黄灯 | 否 |
| `REQUEST_CHANGES` | 有任一条红灯，或红区内有未核项 | **是** |
| `COMMENT` | 只提问/补充，不下结论 | 否（但不算审过） |

**红 / 黄分档（每条 finding 必须标）**
- 🔴 红 = `issue (blocking)`：会导出错误结论、越线、不可逆损失，或使本单目标不成立 → 改完**必须重新送审**
- 🟡 黄 = `issue (non-blocking)` / `nitpick` / `note`：不阻断；二选一：① 当轮改（diff 变 → 须重审）② 不改但**必须**落一条 `docs/BACKLOG.md`
- **硬性**：黄灯条目必须带 `BG-xx` 编号 + 关闭依据占位；**主 AI 合 PR 时逐条对号**，缺一条 → 不许合

**批准钉在 commit 上（取代「审几轮」）**
- 结论必须带 sha：`REVIEW: APPROVE @<40 位 head sha>`。被审的是**那个 sha**，不是“这个 PR”。
- **载体 = PR 评论**（`gh pr comment <n> --body-file`），结论必须在评论**首行**；`/tmp/outbox/*.md` 仅供审查方交接，不作证据（临时目录会清）。
  - **canonical 首行**：只写标记本身——`REVIEW: APPROVE @<40 位 sha>`，要免重跑检查表时加后缀 ` nits=ok`；其余内容从第 2 行写起。首行附任何其他文字（`— 3 项🟢`、`已作废`）都会被精确匹配拒掉。
  - `tools/pr.sh` 只在**首行以 `REVIEW:` 开头**的评论里取最新一条：闲聊（主 AI 回「收到」）不会顶掉批准；**撤回必须写成 `REVIEW: REQUEST_CHANGES @<sha>`** 才算数。
- **防伪边界（如实）**：本机制保证「**合进去的字节 = 被批准的字节**」与「批准文本存在」；**不防同账号伪造**（同 token 同账号，GitHub 也分不出谁贴的）——那一条靠 D-004/§1 角色纪律，不靠本机制。
- **失效**：diff 一变即作废（追加提交 / rebase / 点 Update branch / 分支合入新 main），须重新出结论。**只改 PR 正文或评论、diff 不变 → 批准仍有效。**
  - **纯 rebase 只省重跑、不省重出**：sha 变了就必须重出结论（保住「合的字节 = 批准的字节」）；但若 `git diff <旧 sha> <新 sha> -- <本单涉及文件>` 为空（增量为空，例如只因 main 前进而 rebase），审查位可免重跑 8 项，直接出 `REVIEW: APPROVE @<新 sha> nits=ok` 并在第 2 行注明「增量为空」。
  - 判据是**那个 diff 为空**，不是「作者说这是 rebase」；作者申报不算依据，审查位自己跑。
- **合并三条件**：① 最新一条首行以 `REVIEW:` 开头的评论恰为 `REVIEW: APPROVE @<headRefOid>`（可带 ` nits=ok`）；② `static-gate` 绿且分支已最新（main `strict=true`）；③ 用户签发。
- **不设「连续 N 轮干净」门槛**：轮次可被拆提交刷；D-025 的「每 PR 最多 3 轮」仅作**成本上限**，不当质量判据。
- **D-025 其余仍生效**：复审只看增量 diff、轮次计数。
- **机器判据**（`tools/pr.sh merge` 三道闸）：① `--expect-head` 与 `headRefOid` 不符 → `PR: FAIL head-mismatch`；② PR 评论里找不到 `REVIEW: APPROVE @<expect-head>` → `PR: FAIL no-approve`；③ 缺 `--signoff '<签发原话>'` → 拒。并带 `--match-head-commit` 交服务端原子校验。回归用例：`bash tools/test_approve.sh`（11 例，桩把 JSON 真喂给 jq；缺 jq 打印 SKIP）。

**🟢/nit 的例外（`nits=ok`）**
- 🟢/nit 改动可自行处理，**但仍须对新的 head sha 重新出 `REVIEW: APPROVE @<新 sha>`**：`nits=ok` **只免「重跑 8 项检查表」**，不免 sha 绑定（否则与上一节「diff 变即作废」直接矛盾、永远合不了）。
- **未带 `nits=ok` 即视为需复核**，作者不得自判“这条是 nit”。
- **nit 边界**：只动注释 / 文案 / 格式 / 链接，**不碰可执行语句与任何可验证断言**；越界即升 🟡，重新送审。
- **登记**：每次因 nit 产生的推送，在 PR 评论追加 `NITS: <摘要> | 授权 sha=<带 nits=ok 的 APPROVE 对应 sha> | 门禁=GATE: PASS`。

**送审材料形态（四行式，逐字）**

派单只发下面这一块，**整块放进代码围栏**——否则 URL 会被自动链接、行会被重排，复制出来就变形：

```text
请评审 PR：<PR 链接>
确切范围（GitHub compare）：https://github.com/<owner>/<repo>/compare/<base 40 位 sha>..<head 40 位 sha>
目的：<原始动机，一句话>
请使用 代码审查 技能审查。
```

- **四行，不许增删**：不抄本节检查表、不写自判结论/自测值/筛选摘要（D-023/D-030）、不加「角色/只读」之类（§1 已定义）。
- **代码围栏是形态要求**，不是排版建议：裸写的材料会在粘贴时丢格式，本轮之前已因此错过三次。
- **compare 用两个 40 位 sha**：锚点写死，审查位不必靠本地仓库就能核对范围。
- **`目的` 跨轮逐字不动**（见下节）。
- **确需补充时另起一段**（与四行空行分隔），四行本身逐字不动；不要把补充塞进某一行。
- **叠在未合 PR 上时必须换 base**：若本分支是从另一个未合并 PR 的分支切出来的，`compare` 的 base 用**被叠 PR 的 head**，否则 diff 会混入别人的改动（#99 就因此混进 91% 的 #98 内容；交接包排除记录也记过“堆叠”这条）。
- 生成优先用 `bash tools/pr.sh dispatch <n>`（直接取 base/head/目的，手抄两个 sha 最容易漂）。

**`目的` 冻结（送审材料）**
- `目的` 首轮定稿后**逐字冻结**，跨轮复用；范围变化写进正文「改了什么 / 处置」，**不动 `目的`**。
- **权威方向**：首轮材料的 `目的` 是唯一权威，PR 正文**粘贴**它（不反向从正文推导）。
- `目的` 只写动机：**不描述范围、不含数字**（数字会变，动机不该变）；摘要交给 PR 标题。
- 判据：审查位比对上一轮 `目的`，不一致即可开 🟡（疑似偷换范围）。

**能力声明必须配可执行指针（能 / 已 / 以便 / 支持）**

凡在文档、证据、PR 正文里写「已经能」「已接入」「以便重放」「支持 X」，**必须紧跟一条可跑的命令或一个可 grep 的符号**，让人能当场验证：

- ❌「补丁入库以便重放」→ ✅「重放：`bash tools/fetch_vendor.sh --check`，应逐个打印 3 个补丁」
- ❌「探针已恢复 exclude」→ ✅「`grep -c 'module/ocr' app/build.gradle` = 0」

写不出指针的，标 `TODO(未核)`，不要写成结论（与 §3「外部事实给依据」同一条纪律）。
`gate.sh` 的 `[S3]/[S4]` 就是这条的机器面（孤儿产物 / 工具自测）。

**改结论后必做**：`git grep -n '<旧短语>'` 扫全仓，确认没有别处仍在断言旧结论（本仓已两次踩「修点不修面」：`HANDOFF:19`、交接包 §0/§6）。

**通过才**：主 AI 转正式 → **用户签发** → 主 AI squash 合并（`merge_method=squash`）→ 打 tag
**draft → 正式**：REST `PATCH /pulls/<n>` 传 `{"draft": false}` 会**返回 200 但静默不生效**；必须用 GraphQL `markPullRequestReadyForReview(input:{pullRequestId:<node_id>})`。
**不通过**：只给意见，不动分支

## 6. 证据留痕

- 每轮实测结果写 `docs/evidence/YYYYMMDD-HHMM-<主题>.md`（四段原始数字、md5、设备状态）
- 结论同步进 `docs/HANDOFF.md`（只由主 AI 改）
- 报告原文留在设备 `/data/user/0/org.onmyoji.oas.android/files/oas/cache/`，证据文件不删，只删 `*.raw`

## 7. 回滚

- 回到上一个能跑的版本：`git reset --hard <tag>`（工作区会丢未提交改动，执行前先确认）
- 只想撤一次坏提交：`git revert <sha>`
- 设备侧回滚：`./gradlew :app:assembleDebug` 出旧 tag 的包重新 `pm install -r -t`

## 8. 硬约束（任何分支都不许破）

- 绝不 `wm size` 改分辨率；识别画布恒 1280×720；不改 dpi
- 不注册开机自启（无 BootReceiver / JobScheduler / AlarmManager）
- Gradle 8.14.3 / AGP 8.13.2（不能上 9.x）/ minSdk 26 / targetSdk 35 / arm64-v8a
- 构建只用 `./gradlew`（PATH 上的 gradle 4.31 会报 Task not found）
- 测完必须把手机还给用户（亮屏 + Operit 回前台）

## 9. 并发与 git 权限（重要）

多个会话共享**同一个工作区和同一个分支**，所以 git 写权限必须分开：

| 操作 | 允许方 |
|---|---|
| `git add` / `git commit` / `push` | 主 AI |
| `git checkout` / `merge` / `tag` / `reset` / `revert` | **只有主 AI** |
| `git diff` / `log` / `status` / `show` | 所有人（只读） |

- 其它会话绝对不要 `checkout`/`reset`/`rebase`：会把主 AI 或其他会话的工作区一起切走
- 主 AI 做 `checkout`/`merge` 前先确认：没有 gradle 在跑、且无其它会话在工作区
- 找不到能回滚的点时用最近一个 tag，不要用 `reset --hard` 盲猜

### 9.1 同时活跃上限（硬性，实测内存只剩 401MB / loadavg 18.6）

- 同一时刻**最多 2 个活跃会话**：主 AI + 1 个只读审查位（评审 D 或诊断 B）
- C（文档）与 D 不同时开工；D 做评审期间 B 暂停，反之亦然
- 有人要长时间占设备（四段约 4 分钟）时，另一个只读会话必须先停手
- 超出的活写进 `docs/BACKLOG.md` 排队，**不并行开**


## 10. 一个任务的完整生命周期（照这个走）

1. 主 AI 从最新已验证 tag 切分支：`git checkout -b feat/<主题> <tag>`，记录当前分支名
2. 主 AI 小步实现 + 小步 commit（每次 commit 前跑一次 assembleDebug）
3. 门禁：需要时跑 cv_selftest 32/32 与四段 4/4，结果写 `docs/evidence/`
4. D 按 tag 做 diff 评审、出 APPROVE / REQUEST_CHANGES（只看增量；获批都钉在 sha 上）；主 AI 只验收结论、签发合并
5. 通过 → **squash 合并**进 main（API `merge_method=squash`） → 打 tag → 改 `docs/HANDOFF.md` 结论
6. 不通过 → 留在 feat 分支继续修，历史不污染 main

## 11. 服务端实况（GitHub）与强制力排序

仓库：https://github.com/LinZeroZero/oas-android（public）

| 项 | 现状 |
|---|---|
| main 分支保护 | requires status check **`static-gate`**（strict：分支必须最新） |
| 强制 push / 删分支 | 均禁止 |
| 管理员豁免 | **无**（enforce_admins=true，主 AI 也绕不过去） |
| 评审要求 | **不设 required approvals**；阻断改由 §5 的 `REVIEW: APPROVE @<sha>` 机制等价实现 |

**强制力排序：服务端 CI > 本地 pre-push hook > 人的自律**。

- 为什么不要 required approvals：GitHub 官方明确「PR 作者不能批准自己的 PR」——https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/reviewing-changes-in-pull-requests/reviewing-proposed-changes-in-a-pull-request （Submitting your review 节），
  单人项目开这个必死锁。Martin Fowler 的 Ship/Show/Ask（https://martinfowler.com/articles/ship-show-ask.html）也明确反对把“评审批准”
  当合并前提，并把“每个 PR 都要 2 个 reviewer”列为缺乏信任的信号。
- **但「不设 required approvals」≠「评审不阻塞」**：GitHub 原生的“diff 变则批准失效”机制在单账号下用不了，且原生 `Request changes` 在未开必需评审时**纯属提示、拦不住合并**（同上 Docs 页）；必须由 §5 的 `REVIEW: APPROVE @<sha>` + `tools/pr.sh merge --expect-head` 校验**等价实现**——要保的性质只有一条：**合进去的字节 = 被批准的字节**。
- 黄灯必须落 `docs/BACKLOG.md`，否则等于没评（与 §5 同口径）。
- 本地 hook：`.githooks/pre-push`（进仓库）+ `git config core.hooksPath .githooks`。
  新 clone 要跑一次这条 config；它是护栏不是锁，可 `--no-verify` 绕过。
- 密钥纪律：PAT / 私钥绝不入库；`.gitignore` 已含 `.netrc`、`*.token`、`*.pem`、`*_rsa`。

## 12. 案例：PR #1（首次真实跑通）

| 步骤 | 实际发生 |
|---|---|
| 分支 | `feat/b-daemon-heartbeat`（9 个提交） |
| CI | `static-gate` 绿 → PR `mergeable_state` 从 `blocked` 变 `clean`（证明拦截生效） |
| 合并 | merge commit `929750b`，分支短命，合完即可删（**历史写法**；现行一律 squash，见 D-029） |
| tag | `v0.2.0-b1`（预发布，因 BG-01 未过四段 4/4） |
| 未验收的部分 | 明确写进 merge commit message，不藏在聊天里 |

## 13. 结论口径（性能类必须 n≥3）

- **变更类**（编译 / 装包 / 真机复现）：跑 1 次即可，二值可验。
- **性能/效果类**：**n≥3（建议 5）取中位数**，结论写「中位数 + 区间 + n」；单跑只能写「疑似」，不得写成结论（见 `DECISIONS.md` D-018）。
- **引用外部结论必须带来源**（链接 / 文件名 + 行号）；**内部结论必须带仓库内证据路径**，不许只写「已实测」。
- **outbox 单文件 ≤200 行**；超了按 §1/§2 分段写，一次不要写完一整篇（见 `AGENTS.md §3`）。

## 14. 收工定序的机器判据

真机实验收工按 `AGENTS §5` 执行，并以脚本为准：

```sh
sh tools/teardown.sh              # 真执行 + 逐项核账，末行必须是 TEARDOWN: PASS
sh tools/teardown.sh --dry-run    # 只打印命令，末行 TEARDOWN: DRY-RUN，exit 2
```

- 末行 `TEARDOWN: PASS` 才算收工完成；`TEARDOWN: FAIL a,b,c` 会一次列出**全部**失败项。
- `TEARDOWN: SKIP <原因>`（exit 3）= **当前环境拿不到 Android shell**（本仓终端是 Ubuntu proot，`su` 是 Ubuntu 的 `su`，`am`/`dumpsys`/`settings` 均不存在）。SKIP 既不是 PASS 也不是 FAIL，不可当作收工证据。
- `SKIP: ringing-confirm` 是**已知人工项**（响铃要人耳确认）：不因此判 FAIL，但收工记录里必须写明人工确认过。
- 步骤顺序：先 `kill -9` daemon、停应用，**最后**才核虚拟屏=0（VD 由 daemon 持有；`docs/HANDOFF.md` 收工段的口径就是「杀完再核」）。
- 脚本不在 gate ⑨ 扫描面内（⑨ 只扫 `README.md` 与 `docs/*.md`），见 `docs/BACKLOG.md` 的 BG-53。
