package org.onmyoji.oas.android.diag

import android.content.Context
import android.graphics.BitmapFactory
import android.os.StatFs
import org.json.JSONObject
import org.onmyoji.oas.android.python.PyRuntime
import org.onmyoji.oas.android.root.Device
import org.onmyoji.oas.android.service.KeepAliveService
import org.onmyoji.oas.android.root.DisplayServer
import org.onmyoji.oas.android.root.RootShell
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

enum class CheckState { OK, WARN, FAIL }

data class CheckItem(
    val name: String,
    val state: CheckState,
    val detail: String,
    val costMs: Long = 0,
)

/**
 * 阶段 0 自检：把「Python / NumPy / root / 截图 / 目录 / 空间」这些
 * 决定整条方案是否成立的环节逐个跑一遍，结果直接显示在首页。
 */
object SelfCheck {

    /**
     * @param full true 时才跑「重探针」：det 6 次、设备 import 矩阵、虚拟屏闭环。
     *   默认 false —— 它们合起来要十几秒，且会建/销虚拟屏；日常自检不需要（BG-44）。
     */
    fun runAll(context: Context, full: Boolean = false, onItem: (CheckItem) -> Unit) {
        checkPython(context, full, onItem)
        checkNumpy(onItem)
        checkRoot(onItem)
        checkScreenshot(context, onItem)
        checkWorkdir(context, onItem)
        checkStorage(context, onItem)
    }

    private fun checkPython(context: Context, full: Boolean, onItem: (CheckItem) -> Unit) {
        measure("Python 运行时") {
            PyRuntime.ensureStarted(context)
            val hello = PyRuntime.call("hello")
            // L2 子集烟测：module/base 逐模块 import + 纯计算，结果只落 logcat（不动 UI）
            try {
                android.util.Log.i("OAS_SMOKE", PyRuntime.call("smoke_base"))
            } catch (t: Throwable) {
                android.util.Log.e("OAS_SMOKE", "smoke_base failed: ${t.message}", t)
            }
            // BG-40 OCR 烟测：ppocronnx shim -> OcrRuntime(AAR) -> ONNX
            try {
                android.util.Log.i("OAS_OCR", PyRuntime.call("ocr_probe"))
            } catch (t: Throwable) {
                android.util.Log.e("OAS_OCR", "ocr_probe failed: ${t.message}", t)
            }
            if (full) {
                // BG-41：全图检测（det）烟测（独立 try，避免 det 失败被记成 ocr_probe failed）
                try {
                    android.util.Log.i("OAS_DET", PyRuntime.call("det_probe"))
                } catch (t: Throwable) {
                    android.util.Log.e("OAS_DET", "det_probe failed: ${t.message}", t)
                }
                // BG-49：module/device 逐模块 import 矩阵（只 import，不连设备）
                // 分段打印：整表 JSON ≈3.9 KB，贴 logcat 单条上限（≈4 KB），单条 Log.i 会静默截尾
                // （尾部恰好是 platform2.*/screenshot，截了看起来和「全通过」一样安全）。
                try {
                    val json = PyRuntime.call("device_probe")
                    val chunk = 700
                    val parts = mutableListOf<String>()
                    var off = 0
                    while (off < json.length) {
                        parts.add(json.substring(off, minOf(off + chunk, json.length)))
                        off += chunk
                    }
                    parts.forEachIndexed { idx, part ->
                        android.util.Log.i("OAS_DEV", "part ${idx + 1}/${parts.size} ${part}")
                    }
                } catch (t: Throwable) {
                    android.util.Log.e("OAS_DEV", "device_probe failed: ${t.message}", t)
                }
                // L2 验收① 最小闭环：建虚拟屏 → 起靶子 Activity → 抓帧/OCR/点击/复核 → 销毁屏
                try {
                    if (!DisplayServer.isRunning()) DisplayServer.ensureStarted(context)
                    val did = DisplayServer.create(1280, 720, 320, "oas")
                    if (did > 0) {
                        try {
                            DisplayServer.startActivityOnDisplay(
                                "${context.packageName}/.LoopTargetActivity", did
                            )
                            // 首帧就绪判定放在 loop_probe 里（等画面稳定）；这里只让出一小段
                            Thread.sleep(250)
                            android.util.Log.i("OAS_LOOP", PyRuntime.call("loop_probe", did.toString()))
                        } finally {
                            DisplayServer.destroy(did)   // 不留 oas 屏：收工口径要求归 0
                        }
                    } else {
                        android.util.Log.e("OAS_LOOP", "create display 失败（did=$did）")
                    }
                } catch (t: Throwable) {
                    android.util.Log.e("OAS_LOOP", "loop_probe failed: ${t.message}", t)
                }
                // BG-72：module/ocr 逐模块 import 矩阵（只 import，不加载模型）
                try {
                    val j = PyRuntime.call("ocr_modules_probe")
                    val chunk = 700
                    var off = 0
                    var idx = 0
                    val total = (j.length + chunk - 1) / chunk
                    while (off < j.length) {
                        idx++
                        android.util.Log.i("OAS_OCRMAT", "part $idx/$total " +
                            j.substring(off, minOf(off + chunk, j.length)))
                        off += chunk
                    }
                } catch (t: Throwable) {
                    android.util.Log.e("OAS_OCRMAT", "ocr_modules_probe failed: ${t.message}", t)
                }
                // BG-43：真实游戏界面 OCR（只截图、不点击）。需单独哨兵 files/oas/probe_game
                if (java.io.File(context.filesDir, "oas/probe_game").exists()) {
                    val gameDid = DisplayServer.create(1280, 720, 320, "oas")
                    if (gameDid > 0) {
                        try {
                            DisplayServer.launchOnDisplay(
                                org.onmyoji.oas.android.poc.DisplayPoc.GAME_COMPONENT, gameDid
                            )
                            Thread.sleep(5_000)   // 游戏冷启动；之后由 game_probe 自己等稳定
                            val out = PyRuntime.call("game_probe", gameDid.toString())
                            val chunk = 700
                            var off = 0
                            var idx = 0
                            val total = (out.length + chunk - 1) / chunk
                            while (off < out.length) {
                                idx++
                                android.util.Log.i("OAS_GAME", "part $idx/$total " +
                                    out.substring(off, minOf(off + chunk, out.length)))
                                off += chunk
                            }
                        } finally {
                            DisplayServer.destroy(gameDid)
                        }
                    } else {
                        android.util.Log.e("OAS_GAME", "create display 失败（did=$gameDid）")
                    }
                }
            // BG-83 阶段 2：对 shell 已抓好的 PNG 做离线 OCR（cue 文件：files/oas/ocr_file.txt 里一行路径）。
            // 为什么不直接探针里抓屏：探针要把游戏拉回前台 → app 变后台 → 被 freezer 冻在 OCR 中途。
            // 改成「shell 抓屏/点击 → app 前台读图」，app 始终在前台。
            val ocrCue = java.io.File(context.filesDir, "oas/ocr_file.txt")
            if (ocrCue.exists()) {
                runCatching {
                    val png = ocrCue.readText().lineSequence().map { it.trim() }.firstOrNull { it.isNotEmpty() } ?: ""
                    if (png.isNotEmpty()) {
                        val out = PyRuntime.call("ocr_file_probe", png)
                        android.util.Log.i("OAS_COURT", "ocr_file " + out.take(200))
                    }
                }.onFailure {
                    android.util.Log.e("OAS_COURT", "ocr_file_probe failed: ${it.message}", it)
                }
            }
            // BG-83：游戏内主界面（庭院）验证 —— **主屏当前画面**（display 0）。哨兵 files/oas/probe_game_main
            //  零点击档：把游戏拉回前台 → root screencap 主屏 → det+rec（不动虚拟屏）。
            //  单次点击档：若另有 files/oas/probe_game_tap.txt（白名单关键词，每行一个），
            //  则多一步「安全 tap + BACK 收回」；全屏命中黑名单（抽卡/强化/御魂…）就中止不点。
            if (java.io.File(context.filesDir, "oas/probe_game_main").exists()) {
                // freezer 会冻结后台 app：探针把游戏拉回前台后本进程就是「后台」了（实测被冻在 OCR 中途）。
                // 所以先起前台服务保活，跑完再停。
                val kaErr = runCatching { KeepAliveService.start(context) }.getOrNull()
                if (kaErr != null) android.util.Log.w("OAS_COURT", "keepalive start: $kaErr")
                try {
                    val cfg = java.io.File(context.filesDir, "oas/probe_game_tap.txt")
                    val out = PyRuntime.call(
                        "courtyard_probe",
                        if (cfg.exists()) cfg.absolutePath else ""
                    )
                    val chunk = 700
                    var off = 0
                    var idx = 0
                    val total = (out.length + chunk - 1) / chunk
                    while (off < out.length) {
                        idx++
                        android.util.Log.i(
                            "OAS_COURT",
                            "part $idx/$total " + out.substring(off, minOf(off + chunk, out.length))
                        )
                        off += chunk
                    }
                } catch (t: Throwable) {
                    android.util.Log.e("OAS_COURT", "courtyard_probe failed: ${t.message}", t)
                } finally {
                    // 🟢#2：探针把游戏拉到前台后本进程在后台——这里把 app 拉回前台，免得后续自检在后台跑。
                    runCatching { Device.startApp(context.packageName) }
                    runCatching { KeepAliveService.stop(context) }
                }
            }
            }
            CheckItem("Python 运行时", CheckState.OK, hello)
        }.also(onItem)
    }

    private fun checkNumpy(onItem: (CheckItem) -> Unit) {
        measure("NumPy") {
            if (!PyRuntime.isStarted()) {
                return@measure CheckItem("NumPy", CheckState.FAIL, "Python 未启动")
            }
            val json = JSONObject(PyRuntime.call("probe"))
            val numpy = json.optString("numpy", "")
            if (numpy.isNotEmpty() && json.optBoolean("numpy_matmul_ok")) {
                CheckItem("NumPy", CheckState.OK, "$numpy（矩阵乘法正常）")
            } else {
                val detail = json.optString("numpy_error", json.toString())
                    .replace("\n", " ⏎ ")
                CheckItem(
                    "NumPy",
                    CheckState.FAIL,
                    detail.take(900),
                )
            }
        }.also(onItem)
    }

    private fun checkRoot(onItem: (CheckItem) -> Unit) {
        measure("Root 权限") {
            val id = RootShell.exec("id")
            if (id.output.contains("uid=0")) {
                val size = RootShell.screenSize().lines().firstOrNull().orEmpty()
                CheckItem("Root 权限", CheckState.OK, "$size / ${id.output.lineSequence().first()}")
            } else {
                CheckItem(
                    "Root 权限",
                    CheckState.FAIL,
                    "su 不可用：${id.output.ifBlank { "无输出" }}",
                )
            }
        }.also(onItem)
    }

    private fun checkScreenshot(context: Context, onItem: (CheckItem) -> Unit) {
        measure("root 截图") {
            val target = File(context.cacheDir, "selfcheck/shot.png")
            val result = RootShell.captureScreenshot(target)
            if (!target.exists() || target.length() < 1024) {
                return@measure CheckItem(
                    "root 截图",
                    CheckState.FAIL,
                    "screencap 失败：${result.output.ifBlank { "无输出" }}",
                )
            }
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(target.absolutePath, options)
            val ratio = options.outWidth.toDouble() / options.outHeight.coerceAtLeast(1)
            val state = if (options.outWidth > 0) {
                if (kotlin.math.abs(ratio - 16.0 / 9.0) < 0.02) CheckState.OK else CheckState.WARN
            } else {
                CheckState.FAIL
            }
            val hint = if (state == CheckState.WARN) "，非 16:9，后面要强制 1280x720" else ""
            CheckItem(
                "root 截图",
                state,
                "${options.outWidth}x${options.outHeight}，${target.length() / 1024}KB$hint",
            )
        }.also(onItem)
    }

    private fun checkWorkdir(context: Context, onItem: (CheckItem) -> Unit) {
        measure("工作目录") {
            val dir = File(context.filesDir, "oas")
            val created = dir.exists() || dir.mkdirs()
            val probe = File(dir, ".write_test").apply { writeText("ok") }
            val writable = probe.exists() && probe.readText() == "ok"
            probe.delete()
            if (created && writable) {
                CheckItem("工作目录", CheckState.OK, dir.absolutePath)
            } else {
                CheckItem("工作目录", CheckState.FAIL, "无法写入 ${dir.absolutePath}")
            }
        }.also(onItem)
    }

    private fun checkStorage(context: Context, onItem: (CheckItem) -> Unit) {
        measure("存储空间") {
            val stat = StatFs(context.filesDir.absolutePath)
            val freeGb = stat.availableBytes / 1024.0 / 1024.0 / 1024.0
            CheckItem(
                "存储空间",
                if (freeGb > 1.0) CheckState.OK else CheckState.WARN,
                String.format(Locale.US, "可用 %.1f GB", freeGb),
            )
        }.also(onItem)
    }

    private inline fun measure(name: String, block: () -> CheckItem): CheckItem {
        val start = System.currentTimeMillis()
        val item = runCatching(block).getOrElse { error ->
            CheckItem(name, CheckState.FAIL, error.stackTraceToString().lineSequence().take(6).joinToString(" | "))
        }
        return item.copy(costMs = System.currentTimeMillis() - start)
    }

    fun formatReport(items: List<CheckItem>): String {
        val time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
        return buildString {
            appendLine("OAS Android 自检 $time")
            items.forEach { item ->
                appendLine("[${item.state}] ${item.name} (${item.costMs}ms): ${item.detail}")
            }
        }
    }

    /**
     * 把自检结果落到 filesDir/last_selfcheck.txt。
     * 好处：屏幕息屏/黑屏时也能确认链路是否跑通，用户反馈问题时也能直接发这个文件。
     */
    fun writeReport(context: Context, items: List<CheckItem>): File {
        val file = File(context.filesDir, "last_selfcheck.txt")
        file.writeText(formatReport(items))
        return file
    }
}