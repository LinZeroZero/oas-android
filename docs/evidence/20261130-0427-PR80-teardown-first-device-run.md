# PR #80 · `tools/teardown.sh` 首次真机执行（2026-11-30 04:27）

- **设备**：`ro.build.version.sdk=34`；root = magisk（`context=u:r:magisk:s0`）；`/system/bin/sh` = mksh；**无 `bash`**
- **方式**：`super_admin:shell` 内 `timeout 60 sh <workspace>/tools/teardown.sh`
- **场景**：先造脏 —— `/sdcard/oas_drill.txt`、`/data/local/tmp/oas_drill.log`、`accelerometer_rotation=1`、`user_rotation=1`
- **结果**：`TEARDOWN: PASS`、`EXIT=0`、**DURATION=4s**

## 输出原文（逐字）

```text
== ① 真响铃（人工项）==
  SKIP ringing-confirm：响铃要人耳确认，脚本只能记账，不当作已核
== ② 亮屏 ==
$ input keyevent KEYCODE_WAKEUP
  mWakefulness=Awake
== ③ Operit 回前台（轮询最多 5 s）==
$ am start -n com.ai.assistance.operit/.ui.main.MainActivity
Warning: Activity not started, intent has been delivered to currently running top-most instance.    mCurrentFocus=Window{ab4aeab u0 com.ai.assistance.operit/com.ai.assistance.operit.ui.main.MainActivity}
== ④ 停 daemon（init 收养，force-stop 杀不掉）==
  daemon: 无
== ⑤ 停应用/游戏 ==
  app pid='none' game pid='none'
== ⑥ oas 虚拟屏应为 0（放在 kill/force-stop 之后）==
  oas 屏数=0
== ⑦ rotation 双项复位 ==
  accelerometer_rotation='0' user_rotation='0'
== ⑧ 清临时文件 ==
  /sdcard 残留=0 /data/local/tmp 残留=0
== ⑨ 杀自起 logcat 进程 ==
  logcat 后台进程: 无
---
SKIP: ringing-confirm
TEARDOWN: PASS
```

## 独立复核（不看脚本自报，另跑一次查询）

```
oas_files=0  tmp_files=0  auto_rot=0  user_rot=0  displays=0
daimon=none  focus= com.ai.assistance.operit/.ui.main.MainActivity
```

## 真机才暴露的两个缺陷（均已修；在 proot 里都复现不了）

1. **mksh：大变量经 `printf` 会丢**：`o1=$(dumpsys power)` 得 **135,154 B**，而 `printf "%s" "$o1" | wc -c` = **0**。`dumpsys power` 原本先装变量再 `grep`，因此 `mWakefulness` 永远为空 → 常态 `FAIL not-awake`。修法：在设备侧过滤（`dumpsys … 2>/dev/null | grep -o`），只带回小结果。
2. **引号转义**：`run "… grep -c 'DisplayInfo{"oas"}' …"` 外层双引号里未转义的 `"` 会被 shell 拼成 `DisplayInfo{oas`，恒 0 命中；`sh -n` 也查不出来。改为 `\"oas\"`。

## 未覆盖

- ⑨「杀自起 logcat」未用真实后台 logcat 验（shell 工具会等子进程退出导致会话卡死），只验了「无进程」分支。
- 「真响铃」为人工项，脚本只记 `SKIP`，不当作已核。

## 环境陷阱（记录，避免再踩）

- 本仓终端是 **Ubuntu proot**，`su` 是 Ubuntu 的 `su`，`am`/`dumpsys`/`settings`/`pm` 全不存在 → 脚本前置检查给出 `TEARDOWN: SKIP not-on-device`（exit 3）。**真机验收必须在 `super_admin:shell` 里跑**。
- 给脚本自己写日志别用 `/sdcard/oas_*`：⑧ 会把它清掉（本次实测，日志自己把自己删了）。
