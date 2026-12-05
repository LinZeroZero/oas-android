# BG-49：`module/device` 在 APK 内的 import 矩阵（33 模块 → 4 可跑）

> 时间：2026-12-06 00:52 ｜ 设备：arm64-v8a ｜ APK：**69,473,045 B**（较上一版 +231 KB，即 `module/device` 33 个 .py）
> 口径：只 `importlib.import_module`，**不实例化、不连设备、不发命令**；一个模块炸不影响整表。

## 1. 做法

1. `app/build.gradle`：删掉 `exclude 'module/device/**'`（原来它被整目录排除，所以链路上一直是"未接入"）。
2. `android_entry.py::device_probe()`：硬编码 33 个模块路径逐个 import，记录 `ok` / 异常类型 / `ModuleNotFoundError.name`。
3. `SelfCheck.kt`：自检里加一段 `Log.i("OAS_DEV", PyRuntime.call("device_probe"))`（独立 try，失败不影响其它项）。

## 2. 结果（原样摘录）

```json
{"ok": true, "total": 33, "ok_n": 4,
 "missing_top": {"adbutils": 9, "pydantic": 6, "uiautomator2": 3, "websockets": 3,
                 "win32api": 2, "cached_property": 2, "lxml": 1, "yaml": 1,
                 "winreg": 1, "requests": 1}}
```

**能 import 的 4 个**：`env`、`method.android_impl`、`method.windows`、`pkg_resources`。

| 模块 | 缺哪个包 |
|---|---|
| `app_control` | lxml |
| `connection` | uiautomator2 |
| `connection_attr` | adbutils |
| `control` | websockets |
| `desktop_device` | win32api |
| `device` | yaml |
| `emulator` | winreg |
| `handle` | cached_property |
| `method.adb` | adbutils |
| `method.desktop_impl` | win32api |
| `method.droidcast` | requests |
| `method.minitouch` | websockets |
| `method.nemu_ipc` | websockets |
| `method.scrcpy`（含 const/control/core/options/scrcpy 共 6 个） | adbutils |
| `method.uiautomator_2` | uiautomator2 |
| `method.utils` | uiautomator2 |
| `method.windows_impl` | cached_property |
| `platform2`（含 5 个子模块） | pydantic |
| `screenshot` | adbutils |

## 3. 怎么读这张表（分类，不是"全都缺"）

| 缺口 | 数量 | 与 Android 主线的关系 |
|---|---|---|
| `win32api` / `winreg` | 3 | **无关**：Windows 桌面/模拟器探测分支，Android 上永不走 |
| `adbutils` / `uiautomator2` / `lxml` / `requests` | 14 | **无关**：adb / uiautomator2 / droidcast 三个后端；本机走自己的 daemon 通道，不用 adb |
| `pydantic` | 6 | 只被 `platform2`（模拟器/桌面平台探测）用；已知不可用（无 cp313/arm64 轮子） |
| `websockets` | 3 | `control` / `minitouch` / `nemu_ipc` —— 都是非 Android 后端 |
| `cached_property` / `yaml` | 3 | `handle`、`windows_impl`、`device` 的顶层依赖（这两个是纯 Python 包，**理论上能装**） |

⇒ **33 → 4 不代表"差 29 个包"，而是"29 个里有 20+ 属于用不到的后端"**。

## 4. 关键发现：`method/android_impl.py` 已可加载

上一棒（P0-B）已经写好 Android 本机通道，本次实测**在 APK 内 import 成功**：

- `screenshot_android()`：daemon `grab <did> <raw>` → 读文件 → `oas_device.decode_raw`（16 字节头/fmt=1=RGBA_8888）→ letterbox 到 1280×720 → **BGR**。
- `click_android(x, y)`：1280×720 画布坐标 → `oas_device.canvas_to_device` → `Device.tapOnDisplay`（`input -d <displayId> tap`，不碰主屏）。
- 依赖只有 stdlib + numpy + `module.logger`（rich）+ 惰性 `import oas_device` / `from java import jclass`；`AndroidImpl` 自带 `_android_display_id` 缓存，**不需要 `Device` 实例**。

⇒ 最小闭环（B 步）可以**完全不装任何包**：直接 `AndroidImpl()` 起跑，绕开 `Device` → `connection` → adbutils 整条链。

## 5. 局限

- 本表只证明 **import 是否成功**，不证明运行正确（`screenshot_android`/`click_android` 尚未在 APK 内实跑）。
- `device_probe` 的模块清单是硬编码的 33 条；新增模块要同步（否则矩阵会漏）。
- 自检新增一次 `device_probe`，耗时 ~0.1 s（纯 import），可忽略。

## 6. 复现

```sh
./gradlew :app:assembleDebug && pm install -r -t app/build/outputs/apk/debug/app-debug.apk
setsid logcat -s OAS_DEV:V > /data/local/tmp/oas_dev.log &
am force-stop org.onmyoji.oas.android; am start -n org.onmyoji.oas.android/.MainActivity
sleep 95; grep OAS_DEV /data/local/tmp/oas_dev.log | tail -1
sh tools/teardown.sh        # 末行 TEARDOWN: PASS
```