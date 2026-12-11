# BG-72：`module/ocr` 正式解禁（6/6 可加载 + OAS 自己的 `Digit` 可用）

> 时间：2026-12-11 21:47 ｜ 设备：arm64-v8a ｜ APK 85,561,558 B（含 cn2an/proces，比解禁前 +11 MB）
> 前置：`docs/evidence/20261211-2014-BG-72-ocr-modules-matrix.md`（当时的 2/6 与两个卡点）

## 1. 结果

```json
{"ok": true, "total": 6, "ok_n": 6, "missing_top": {},
 "rows": [{"m":"base_ocr","ok":true},{"m":"models","ok":true},{"m":"ppocr","ok":true},
          {"m":"rpc","ok":true},{"m":"sub_ocr","ok":true},{"m":"utils","ok":true}],
 "api": {"ok": true, "cls": "Digit", "ret_type": "int", "after_process('I234')": 1234}}
```

- **import 层 6/6**（此前 2/6）。
- **API 层**：`module.ocr.sub_ocr.Digit` 能构造，`after_process('I234')` → `1234`（int）——
  走的是 **OAS 自己的后处理代码**（`I→1`、只留数字），不是我们的探针。
  ⚠ 第一次跑这条时我断言「返回必须是 str」，结果是 **int**，于是报了 `ok:false` ——
  已改为按 `str(out)` 比较，并把 `ret_type` 一并输出。

## 2. 三个卡点是怎么过的

| 卡点 | 处置 | 关键事实 |
|---|---|---|
| `zerorpc`（3 模块） | 新增 `app/src/main/python/zerorpc.py` 空 shim | 只在 `rpc.py:12` 顶部 import；真正调用在函数体（`zerorpc.Server`/`Client`），`ModelProxy` **不继承**它 ⇒ App 内不走 RPC，实例化即抛带说明的 RuntimeError |
| `cn2an`（1 模块） | `pip { install "cn2an" }` | **Chaquopy 有轮子**：`cn2an-0.5.24-py3-none-any` + `proces-0.1.7` |
| `deploy`（3 模块，链上第 3 层） | **给 vendor 打 4 行补丁**：`patches/bg72-server-init-deploy-optional.patch` | 需求只有一句——`module/server/__init__.py` 里 `import deploy.logger` 后赋值；改成 `try/except ImportError: pass` |

## 3. 一个踩出来的坑：Gradle 的 `exclude` 是全源集合生效的

第一版把 `deploy` 写成 `app/src/main/python/deploy/logger.py` 替身，结果**仍报 `No module named 'deploy'`**。
原因：`exclude 'deploy/**'` 写在 `python { srcDirs += ['../vendor/oas'] }` 这块里，**对整组源根生效**——
它同时排除了 `app/src/main/python/deploy/**`，也就是把我们自己的替身一起干掉了。

⇒ 结论：**app 侧不能靠"同名包"覆盖被 exclude 的 vendor 目录**；要么打 `patches/`，要么改 exclude 语义。
本单选了 `patches/`（与既有 `p0b-android-impl.patch` 同一机制），并把补丁文件落进仓库以便重放。

## 4. 与已有能力的关系

- `module/ocr/ppocr.py` 是 `class TextSystem(ppocronnx.predict_system.TextSystem)` ⇒ 解禁后 OAS 侧**自动复用**我们自建的 `ppocronnx` shim，不会长出第二套 OCR。
- 因此解禁**没有**带来新模型、新推理路径；只是让 OAS 的 `BaseCor`/`Single`/`Digit` 这层封装变得可加载、可构造。

## 5. 局限（别当成"OAS OCR 端到端跑通了"）

- **只到「构造 + 纯函数后处理」**，没调 `BaseCor.ocr()`：那需要 config、模型实例与真实截图，属于端到端。
- `module/config/**` 仍随包但**依赖 pydantic 不可用** ⇒ 走 config 的那条链依旧不通（另一件待办）。
- APK 从 69.4 MB 涨到 **85.6 MB**（+cn2an/proces 及 numpy/pillow 重装），发行版需要评估体积。
- `deploy` 只补了 `logger`：其它 `deploy.*`（config/git/pip/process）在 App 内仍不可用——若将来 `server.updater` 之类被导入会再次缺包。

## 6. 收工核账（AGENTS §5）

```
probe_full 哨兵已删
$ sh tools/teardown.sh | tail -2
SKIP: ringing-confirm
TEARDOWN: PASS

oas屏=0  daemon=0  app=0（另手工 am force-stop 确保）  game=0  logcat=0
/data/local/tmp 残留=0   rotation=0/0
```

## 7. 复现

```sh
# 前提：app/build.gradle 已删掉 exclude 'module/ocr/**'，pip 里有 cn2an，且有 zerorpc.py shim
#       vendor 已应用 patches/bg72-server-init-deploy-optional.patch
./gradlew :app:assembleDebug && pm install -r -t app/build/outputs/apk/debug/app-debug.apk
touch /data/user/0/org.onmyoji.oas.android/files/oas/probe_full
setsid logcat -s OAS_OCRMAT:V | sed -E 's/.*part [0-9]+\/[0-9]+ //' > /tmp/ocr.json   # 分片拼接（见 BG-68）
am force-stop org.onmyoji.oas.android; am start -n org.onmyoji.oas.android/.MainActivity
sleep 45; grep -o '"ok_n": [0-9]*' /tmp/ocr.json
rm -f /data/user/0/org.onmyoji.oas.android/files/oas/probe_full
```