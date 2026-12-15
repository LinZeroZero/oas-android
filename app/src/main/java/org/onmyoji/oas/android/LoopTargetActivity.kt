package org.onmyoji.oas.android

import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.ComponentActivity

/**
 * 最小闭环的**靶子界面**（L2 验收①：抓帧 → OCR → 点击 → 帧变化）。
 *
 * 设计要点（2026-12-10 评审 🟡#1 之后改的）：
 * 靶子必须是**居中小方块**，四周留白。上一版把 `TextView` 直接 `setContentView`，
 * 等于整屏可点 —— 那样「点 OCR 框中心」和「随便点屏内一点」效果一样，
 * `roi_diff` 只能证明「点击到达了这块屏」，证明不了「坐标来自识别结果」，反例也构造不出来。
 *
 * 现在：
 * - 点方块（正中 360×200）→ 方块变红；
 * - 点四周留白 → 什么都不发生（反例对照）。
 *
 * 文本用数字 `1234`：rec 在数字上最强（历史 `123` → 0.9958），
 * 这样能真正命中「target」分支，而不是靠 `results[0]` 兜底。
 */
class LoopTargetActivity : ComponentActivity() {

    private var tapped = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val box = TextView(this).apply {
            text = "1234"
            textSize = 56f
            gravity = Gravity.CENTER
            setTextColor(Color.BLACK)
            setBackgroundColor(Color.WHITE)
            isClickable = true
            isFocusable = true
            setOnClickListener {
                tapped = !tapped
                setBackgroundColor(if (tapped) Color.RED else Color.WHITE)
            }
        }

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.WHITE)
            addView(
                box,
                FrameLayout.LayoutParams(360, 200).apply { gravity = Gravity.CENTER }
            )
        }
        setContentView(root)
    }
}