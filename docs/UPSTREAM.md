# 上游（OnmyojiAutoScript）来源与许可

本文记录 `vendor/oas` 里那份上游代码**到底是从哪来的**、怎么复现、以及许可义务。
`vendor/` 不入 git（见 `.gitignore`），所以「可复现」全靠这份记录 + `tools/fetch_vendor.sh`。

## 1. 上游

| 项 | 值 |
|---|---|
| 仓库 | https://github.com/nearaura/OnmyojiAutoScript |
| 类型 | Python 手游脚本（阴阳师 / Onmyoji），带 GUI 与 OCR/识别流水线 |
| 许可 | **GPL-3.0**（见上游 `LICENSE`；本仓库 `LICENSE` 同为 GPL-3.0，修改声明见 README） |
| 默认分支 | `dev`（**不是** `main`，也不是 `master`） |

## 2. 本地 pin（2026-12-17 更新）

```
url     = https://github.com/nearaura/OnmyojiAutoScript
ref     = dev
commit  = a9732b93bc643705496fec3d7fbc354e5c6f8bc4   (2026-12-17 fetch)
patches = patches/bg72-server-init-deploy-optional.patch patches/oas-3.13.patch patches/p0b-android-impl.patch
```

> 上一版 pin 是 `dev@f1ba2a5c`（2026-11-14）；2026-12-17 升到 pin 块里的 commit，3 个补丁重放全部 applied
> （`bash tools/fetch_vendor.sh --check` → `CHECK: OK`；`.oas-ref` 已生成，内容与 pin 块逐字相同）。
> 升后实测**未留证据文件**（`docs/evidence/` 无 `20261217*` 条目）→ 按 D-042 以下数字一律 TODO(未核)：
> smoke_base ok=8/fail=0、ocr_modules 6/6（Digit after_process=1234）、device 矩阵 4/33、loop_probe roi 149.68 / blank_roi 0.0。

**怎么确定的**（可重复验证，不联网也能验）：

```bash
# ① 本地 vendor 的提交 / pin 记录 / 补丁态
git -C vendor/oas rev-parse HEAD   # → 与 pin 块的 commit 逐字相同
cat vendor/oas/.oas-ref            # → url/ref/commit/patches 与 pin 块一致
bash tools/fetch_vendor.sh --check # → CHECK: OK（3 个补丁均 applied）

# ② 改动范围 = 补丁覆盖的文件 + .oas-ref（多出别的文件 = vendor 被手工改过）
git -C vendor/oas status --porcelain
```

`status` 应正好是这几行：`M module/base/utils/utils.py`（`oas-3.13.patch`）、
`M module/server/__init__.py`（`bg72-…patch`）、`M module/device/control.py` +
`M module/device/screenshot.py` + `?? module/device/method/android_impl.py`（`p0b-android-impl.patch`）、
`?? .oas-ref`（脚本写的 pin 记录）。所以 `vendor/oas` = 上游 pin 块的 commit + `patches/` 下 3 个补丁。

从零核对（要联网，命令可直接复制；URL 见 §1）：

```bash
git clone --depth 1 -b dev https://github.com/nearaura/OnmyojiAutoScript /tmp/oasm
git -C /tmp/oasm rev-parse HEAD          # → 应与 pin 块的 commit 逐字相同（sha 别照抄本文）
for f in README.md gui.py requirements.txt module/base/utils/utils.py; do
  echo "$f ours=$(git hash-object vendor/oas/$f) up=$(git hash-object /tmp/oasm/$f)"
done
```

期望：`README.md` / `gui.py` / `requirements.txt` 的 `ours=` 与 `up=` 相同；
`module/base/utils/utils.py` 不同，差异就是 `patches/oas-3.13.patch`
（`np.int` → `np.int64`，Python 3.13 / 新版 numpy 已移除 `np.int`）。

其他可用 ref（`git ls-remote --tags --heads` 现查，sha 别照抄本文）：

- 分支：`dev`（默认）、`master`（较旧的一条线）、`solana`
- 标签：`oas-install-v0.0.1` / `-v0.0.2` / `-v0.0.3` / `oas-install-v1.0.0`（2023-12-06）
  —— 这些 tag 都**早于**当前 `dev`，不要拿它们当 pin。

## 3. 拉取与打补丁

```bash
bash tools/fetch_vendor.sh                 # 默认 REF=dev，拉到 vendor/oas 并打补丁
REF=<tag|branch|sha> bash tools/fetch_vendor.sh   # 换 pin（例如回归到某个旧 tag）
bash tools/fetch_vendor.sh --check         # 只校验：vendor 是否 git 仓库 / 补丁是否已打 / pin 记录
```

脚本行为（幂等）：

- `vendor/oas` 不是 git 仓库时**就地 `git init`**，再 `fetch --depth 1` + `reset --hard`
  + `clean -xdf` 对齐上游 —— **不删目录重建**，避免误删本地改动/缓存；
- 已经是 git 仓库时只做 fetch + reset + clean；
- 补丁的 strip level 由 `strip_level()` 按补丁首行自动判：`oas-3.13.patch` 的头是
  `--- /tmp/utils.py.orig` → **-p0**；另两个是 `--- a/vendor/...` → **-p1**；
  判错会报 `No such file or directory`；
- 已打过补丁（`--check --reverse` 通过）就跳过，重复执行不会失败；
- 成功后写 `vendor/oas/.oas-ref`（url / ref / commit / 时间 / 补丁路径），下次 `--check`
  可直接读它核对 pin；
- 上游 pin 块的 commit 起多出顶层目录 `bin/dev_tools/fluentui/tests/website/.github`（约 19 MB）；
  已在 `app/build.gradle` 的 chaquopy excludes 里排掉（不打包进 APK）。

## 4. 许可与归属（重要）

- 上游 OnmyojiAutoScript 为 **GPL-3.0**；本仓库是它的修改版/移植版，同样以 **GPL-3.0**
  发布，保留原作者信息，仅供学习交流。
- `vendor/oas` 属于「随仓库一起分发时要一并提供源码与许可」的部分：分发包（APK / zip）
  里若包含上游 Python 代码，必须同时给出 `LICENSE` 全文与本文件；
  见 `THIRD_PARTY_NOTICES.md` 的归属清单。
- 只做**兼容性补丁**（Python 3.13 / numpy 2.x 的 API 变更），不改变上游语义，
  不删除版权声明，不再额外附加限制。
- 上游代码**不复制进 `app/src`**：`vendor/` 只在构建/打包阶段被引用，避免把 GPL 代码
  和本项目自己的 Kotlin 代码混成一锅（许可边界仍在，只是物理上分开）。