package br.com.jonatha.lume

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.accessibility.AccessibilityManager

// Both the system's Edit command and a second tap use the same, gated
// Flutter navigator. Only an installed instance of one of our providers is valid.
private fun Activity.ownsPanel(id: Int): Boolean {
    val provider = AppWidgetManager.getInstance(this).getAppWidgetInfo(id)?.provider ?: return false
    return widgetSizes.values.any { placements ->
        placements.values.any { provider == ComponentName(this, it) }
    }
}

private fun Activity.openWidget(id: Int, tap: String) {
    startActivity(Intent(this, MainActivity::class.java).setAction(OPEN)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        .putExtra(KEY, id).putExtra(TAP, tap))
}

class WidgetConfigureActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (intent.action == AppWidgetManager.ACTION_APPWIDGET_CONFIGURE && ownsPanel(id)) {
            setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
            openWidget(id, "settings")
        }
        finish()
    }
}

// RemoteViews exposes clicks, not raw touch events. A private activity gives
// brief pressed feedback over just the tapped target for the double-tap window.
// Never wait for or capture a second touch when a launcher omits the bounds.
class WidgetTapActivity : Activity() {
    private var delivered = false
    private var feedback: View? = null
    private val single = Runnable { dispatch(intent.getStringExtra(TAP) ?: "open") }

    private fun dispatch(action: String) {
        if (delivered || isFinishing) return
        delivered = true
        feedback?.removeCallbacks(single)
        openWidget(intent.getIntExtra(KEY, -1), action)
        finish()
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (state != null || intent.action != OPEN || !ownsPanel(intent.getIntExtra(KEY, -1))) {
            finish()
            return
        }
        val bounds = intent.sourceBounds
        val screen = resources.displayMetrics
        val accessibility = getSystemService(ACCESSIBILITY_SERVICE) as AccessibilityManager
        if (bounds == null || bounds.isEmpty || bounds.left < 0 || bounds.top < 0 ||
            bounds.right > screen.widthPixels || bounds.height() > screen.heightPixels ||
            accessibility.isTouchExplorationEnabled) {
            single.run()
            return
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN)
        window.attributes = window.attributes.apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = bounds.left
            y = bounds.top
            width = bounds.width()
            height = bounds.height()
        }
        val target = View(this).apply {
            background = GradientDrawable().apply {
                cornerRadius = 20 * screen.density
                setColor(0x2057eabb)
                setStroke((screen.density * 1.5f).toInt(), 0x9057eabb.toInt())
            }
            filterTouchesWhenObscured = true
            setOnClickListener { dispatch("settings") }
        }
        feedback = target
        setContentView(target)
        target.postDelayed(single, ViewConfiguration.getDoubleTapTimeout().toLong())
    }

    override fun onPause() {
        feedback?.removeCallbacks(single)
        if (!delivered) finish()
        super.onPause()
    }
}
