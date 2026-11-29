# PR #80 · `tools/teardown.sh` 真机执行（2026-11-30 04:27 / 05:0x 两跑）

## 被测版本

| 项 | 值 |
|---|---|
| PR | #80 |
| 被测提交 | `23c78c73b417220f6cb141e7c1bc01757610174c` |
| 被测文件 | `tools/teardown.sh`，**md5 `ee86a28131ec9655496a6b50924ecc47`**（设备侧 `md5sum` 与本地逐字一致） |
| 本次**未覆盖** | 「真响铃」人工项；`pkill` 返回 rc=1 的竞态（本轮未复现）|

> 上一轮评审指出：旧证据对应的是 `b8ef8482`（md5 `bad4a4ac…`），与 head 不同源。已**在被测提交上重跑一次**，并用设备侧 md5 对齐，本节即为对齐结果。

## 环境

- `ro.build.version.sdk=34`；root = magisk（`context=u:r:magisk:s0`）；`/system/bin/sh` = mksh；**无 `bash`**
- 方式：`super_admin:shell` 内 `timeout 70 sh <workspace>/tools/teardown.sh`（走 `DIRECT=1`，不经 `su`）

## 场景与结果

先造脏：`/sdcard/oas_drill.txt`、`/data/local/tmp/oas_drill.log`、`accelerometer_rotation=1`、`user_rotation=1`。

**结果：`TEARDOWN: PASS`、`EXIT=0`、`DURATION=4s`**

## 输出原文（逐字）

```text
== ① 真响铃（人工项）==
  SKIP ringing-confirm：响铃要人耳确认，脚本只能记账，不当作已核
== ② 亮屏 ==
$ input keyevent KEYCODE_WAKEUP
  mWakefulness=Awake
== ③ Operit 回前台（轮询最多 5 s）==
$ am start -n com.ai.assistance.operit/.ui.main.MainActivity
Starting: Intent { cmp=com.ai.assistance.operit/.ui.main.MainActivity }
Warning: Activity not started, intent has been delivered to currently running top-most instance.    mCurrentFocus=Window{ab4aeab u0 com.ai.assistance.operit/com.ai.assistance.operit.ui.main.MainActivity}
== ④ 停 daemon（init 收养，force-stop 杀不掉）==
  daemon: 无
== ⑤ 停应用/游戏 ==
$ am force-stop org.onmyoji.oas.android
$ am force-stop com.netease.onmyoji
  app pid='none' game pid='none'
== ⑥ oas 虚拟屏应为 0（放在 kill/force-stop 之后）==
  oas 屏数=0
== ⑦ rotation 双项复位 ==
$ settings put system accelerometer_rotation 0
$ settings put system user_rotation 0
  accelerometer_rotation='0' user_rotation='0'
== ⑧ 清临时文件 ==
$ rm -f /sdcard/oas_*
$ rm -f /data/local/tmp/oas_*
  /sdcard 残留=0 /data/local/tmp 残留=0
== ⑨ 杀自起 logcat 进程 ==
  logcat 后台进程: 无
---
SKIP: ringing-confirm
TEARDOWN: PASS
```

## 独立复核（不看脚本自报，另跑一次查询）

```
oas_files=0  tmp_files=0  auto_rot=0  user_rot=0  displays=0  daemon=none  logcat=none
```

## 真机才暴露的两个缺陷（均已修；proot 里复现不了）

1. **mksh：大变量经 `printf` 会丢**：`o1=$(dumpsys power)` 得 **135,154 B**，而 `printf "%s" "$o1" | wc -c` = **0**。修法：设备侧过滤（`dumpsys … 2>/dev/null | grep -o`），只带回小结果。
2. **引号转义**：`run "… grep -c 'DisplayInfo{"oas"}' …"` 外层双引号里未转义的 `"` 会被拼成 `DisplayInfo{oas`，恒 0 命中，`sh -n` 也查不出来。改为 `\"oas\"`。

## ⑨「有进程」分支（2026-11-30 04:58 补验）

为避免 `pkill -f` 把包装 shell 一起杀掉（自匹配），驱动器写成文件执行，命令行里只有 `sh /data/local/tmp/drill.sh`。

```text
== 起一个后台 logcat -s OAStest ==
pids_before=[14955 ]
my_pid=14954 wrapper_cmdline=sh /data/local/tmp/drill.sh
== ⑨ 杀自起 logcat 进程 ==
  logcat pid=14955
$ pkill -f '[l]ogcat -s'
---
SKIP: ringing-confirm
TEARDOWN: PASS
=== TEARDOWN_EXIT=0 DURATION=5s ===
pids_after=[]
```

→ ⑨ **检出 1 个 → `pkill` 执行 → 事后 0 个**，且包装 shell（pid 14954）未被误杀；脚本整体 `PASS` / `EXIT=0` / **5 s**。

事后现场：`leftover_logcat=none`、`oas_files=0`、`tmp_oas=0`、`focus=Operit`。

## 环境陷阱（记录）

- 本仓终端是 **Ubuntu proot**，`su` 是 Ubuntu 的 `su`，`am`/`dumpsys`/`settings`/`pm` 全不存在 → 脚本前置检查给出 `TEARDOWN: SKIP not-on-device`（exit 3）。**真机验收必须在 `super_admin:shell` 里跑**。
- 给脚本自己写日志别用 `/sdcard/oas_*`：⑧ 会把它清掉。
