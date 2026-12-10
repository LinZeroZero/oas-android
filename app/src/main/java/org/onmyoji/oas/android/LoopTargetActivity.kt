package org.onmyoji.oas.android

import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.TextView
import androidx.activity.ComponentActivity

/**
 * 最小闭环的**靶子界面**（L2 验收①：抓帧 → OCR → 点击 → 帧变化）。
 *
 * 为什么单独做一个 Activity 而不是拿主界面：主界面一进来就会跑 SelfCheck，
 * 而 SelfCheck 里挂着 loop_probe —— 拿它当靶子会递归。
 *
 * 行为只有一件事：白底黑字「OAS TAP TARGET」，点一下底色变红、再点变白。
 * 于是「点击是否真的投递到这块屏」可以用**点击点周围 ROI 的像素差**判定，
 * 不依赖整帧 md5（BG-34 结论：静止画面也有 ~1.2% 天然抖动）。
 */
class LoopTargetActivity : ComponentActivity() {

    private var tapped = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val view = TextView(this).apply {
            text = "OAS TAP TARGET"
            textSize = 44f
            gravity = Gravity.CENTER
            setTextColor(Color.BLACK)
            setBackgroundColor(Color.WHITE)
            setOnClickListener {
                tapped = !tapped
                setBackgroundColor(if (tapped) Color.RED else Color.WHITE)
            }
        }
        setContentView(view)
    }
}