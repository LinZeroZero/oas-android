# BG-72：`module/ocr` 在 APK 内的 import 矩阵（6 模块 → 2 可加载）

> 时间：2026-12-11 20:14（解禁态）/ 20:17（恢复 exclude 后）｜设备：arm64-v8a
> 口径：与 BG-49 的 device 矩阵同格式 —— 只 `import_module`，**不实例化、不加载模型、不连设备**。

## 1. 为什么要测它

`module/atom/ocr.py`、`script.py`、`server.py` 全都 `from module.ocr...`，而 `module/ocr/**` 一直是 exclude。
**离「OAS 自己的逻辑真正跑起来」最近的一步，卡在这个从没被量过的目录上**（此前只测过 `module/device`）。

## 2. 结果（解禁态，原始输出）

```json
{"ok": true, "total": 6, "ok_n": 2,
 "missing_top": {"zerorpc": 3, "cn2an": 1},
 "rows": [
   {"m": "base_ocr", "ok": false, "err": "ModuleNotFoundError: No module named 'zerorpc'", "missing": "zerorpc"},
   {"m": "models",   "ok": false, "err": "ModuleNotFoundError: No module named 'zerorpc'", "missing": "zerorpc"},
   {"m": "ppocr",    "ok": true},
   {"m": "rpc",      "ok": false, "err": "ModuleNotFoundError: No module named 'zerorpc'", "missing": "zerorpc"},
   {"m": "sub_ocr",  "ok": false, "err": "ModuleNotFoundError: No module named 'cn2an'",  "missing": "cn2an"},
   {"m": "utils",    "ok": true}
 ]}
```

**2/6 可加载**：`ppocr`（就是我们现在用的 TextSystem）、`utils`。

## 3. 两个卡点的性质（决定好不好补）

| 包 | 用在哪 | 是否真的需要 |
|---|---|---|
| `zerorpc` | `rpc.py:12` 顶部 `import`；真正使用在**函数体内**（`zerorpc.Server(...)`、`ModelProxy.__init__` 里的 `zerorpc.Client()`）；`ModelProxy` **不继承** zerorpc | **App 内不需要**：那是「OCR 起独立进程、走 RPC」的路。只需一个**空模块 shim** 让 import 通过 |
| `cn2an` | `sub_ocr.py:7` 顶部 import；`sub_ocr.py:239` 用 `cn2an.cn2an(result, 'smart')` 做**中文数字→阿拉伯** | **需要**：中文 OCR 结果（如 `十连`）要靠它转数字。纯 Python 包，Chaquopy 有可能有轮子 |

⇒ 两个都不是硬墙：一个用 shim 绕开（且绕开的正是 App 不用的路径），一个大概率能 pip 装。

## 4. 恢复 exclude 后的行为（防误读）

本轮**只测不解禁**——测完把 `exclude 'module/ocr/**'` 加回去了，避免 4/6 损坏的模块进 main。
但那样一来探针会"全挂"，看起来像 OCR 彻底不行。所以探针加了前置判断：

```json
{"ok": false, "err": "module/ocr 未打包（build.gradle 里仍 exclude，见 BG-72）；解禁需先补 zerorpc/cn2an"}
```

用 `importlib.util.find_spec("module.ocr")` 区分「没打包」与「打包了但缺包」——避免又一次「失败长得像成功/像全挂」。

## 5. 与 BG-43/BG-64 的关系

- 现在跑通的 `ppocr`（TextSystem）**恰好就是** `module/ocr` 里唯一能用的一环 ⇒ 我们已有的 OCR 能力不会因为解禁与否而改变。
- 真正被卡住的是 `base_ocr`（`BaseCor`/`OcrMode` 那层封装）与 `sub_ocr`（`Full`/`Single`/`Digit` 等具体识别器）——OAS 业务代码用的正是这层。

## 6. 收工核账

```
probe_full 哨兵已删
$ sh tools/teardown.sh | tail -2
SKIP: ringing-confirm
TEARDOWN: PASS

oas屏=0  daemon=0  app=0  game=0  logcat=0
/data/local/tmp 残留=0   rotation=0/0
```

## 7. 复现

```sh
# 解禁：注释掉 app/build.gradle 里的 exclude 'module/ocr/**'
./gradlew :app:assembleDebug && pm install -r -t app/build/outputs/apk/debug/app-debug.apk
touch /data/user/0/org.onmyoji.oas.android/files/oas/probe_full      # 完整档才跑
setsid logcat -s OAS_OCRMAT:V > /data/local/tmp/oas_ocr.log &
am force-stop org.onmyoji.oas.android; am start -n org.onmyoji.oas.android/.MainActivity
sleep 45; grep OAS_OCRMAT /data/local/tmp/oas_ocr.log | tail -1
rm -f /data/user/0/org.onmyoji.oas.android/files/oas/probe_full
```