package br.com.jonatha.lume

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

enum class Panel(val provider: Class<out AppWidgetProvider>, val title: Int, val icon: Int) {
    Quick(QuickWidget::class.java, R.string.cv_quick, R.drawable.cv_quick),
    Balance(BalanceWidget::class.java, R.string.cv_balance, R.drawable.cv_balance),
    Budget(BudgetWidget::class.java, R.string.cv_budget, R.drawable.cv_budget),
    Due(DueWidget::class.java, R.string.cv_due, R.drawable.cv_due),
    Flow(FlowWidget::class.java, R.string.cv_flow, R.drawable.cv_flow),
    Review(ReviewWidget::class.java, R.string.cv_review, R.drawable.cv_review),
    Next(NextWidget::class.java, R.string.cv_next, R.drawable.cv_next),
    Late(LateWidget::class.java, R.string.cv_late, R.drawable.cv_late),
    Today(TodayWidget::class.java, R.string.cv_today, R.drawable.cv_today);

    fun ids(context: Context): IntArray = AppWidgetManager.getInstance(context)
        .getAppWidgetIds(ComponentName(context, provider))
}

class QuickWidget : CentaventoWidget(Panel.Quick)
class BalanceWidget : CentaventoWidget(Panel.Balance)
class BudgetWidget : CentaventoWidget(Panel.Budget)
class DueWidget : CentaventoWidget(Panel.Due)
class FlowWidget : CentaventoWidget(Panel.Flow)
class ReviewWidget : CentaventoWidget(Panel.Review)
class NextWidget : CentaventoWidget(Panel.Next)
class LateWidget : CentaventoWidget(Panel.Late)
class TodayWidget : CentaventoWidget(Panel.Today)

private const val OPEN = "br.com.jonatha.lume.WIDGET"
private const val HIDE = "br.com.jonatha.lume.HIDE"
private const val KEY = "widgetId"
private const val TAP = "tap"
private val taps = listOf("open", "settings", "expense", "income", "transfer", "row0", "row1", "row2")

private fun Context.store() = getSharedPreferences("centavento.panels.v1", Context.MODE_PRIVATE)
private fun Context.read(key: String) = JSONObject(store().getString(key, null) ?: "{}")
private fun Context.clearPanel(id: Int) {
    store().edit().remove("data$id").remove("config$id").apply()
}

abstract class CentaventoWidget(private val panel: Panel) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) update(context, panel, id)
        WidgetBridge.notifyApp()
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        update(context, panel, id)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        for (id in ids) context.clearPanel(id)
        WidgetBridge.notifyApp()
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != HIDE) return super.onReceive(context, intent)
        val id = intent.getIntExtra(KEY, -1)
        if (id !in panel.ids(context)) return
        val config = context.read("config$id").put("show", false)
        context.store().edit().putString("config$id", config.toString()).remove("data$id").apply()
        update(context, panel, id)
        WidgetBridge.notifyApp()
    }
}

private fun update(context: Context, panel: Panel, id: Int) {
    val manager = AppWidgetManager.getInstance(context)
    val prefs = context.store()
    val config = context.read("config$id")
    val visible = config.optBoolean("show") && !prefs.getBoolean("locked", true)
    val data = if (visible || panel == Panel.Quick) context.read("data$id") else JSONObject()
    val card = PanelView(context, panel, context.read("theme"), config, data, visible) { tap ->
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        if (tap == "hide") {
            val hide = Intent(context, panel.provider).setAction(HIDE).putExtra(KEY, id)
            PendingIntent.getBroadcast(context, id, hide, flags)
        } else {
            val open = Intent(context, MainActivity::class.java).setAction(OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(KEY, id).putExtra(TAP, tap)
            PendingIntent.getActivity(context, id * 10 + taps.indexOf(tap), open, flags)
        }
    }
    manager.updateAppWidget(id, card.layout(manager.getAppWidgetOptions(id)))
}

// Only the unlocked Flutter navigator can consume a tap. Nothing in a launch
// intent is used as an account, budget or transaction identifier.
class WidgetBridge(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "centavento/widgets")
    private var pending: Pair<Int, String>? = null
    private val prefs = context.store()

    companion object {
        private var running: WidgetBridge? = null
        fun notifyApp() { running?.channel?.invokeMethod("changed", null) }
    }

    private fun installed() = Panel.values().flatMap { panel ->
        panel.ids(context).map { id -> id to panel }
    }.toMap()

    private fun providerFor(id: Int): Panel? {
        val component = AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider ?: return null
        return Panel.values().firstOrNull { component == ComponentName(context, it.provider) }
    }

    private fun selection(id: Int, panel: Panel): Map<String, Any> {
        val config = context.read("config$id")
        return mapOf("id" to id, "kind" to panel.name, "ref" to config.optString("ref"),
            "show" to config.optBoolean("show"), "quick" to config.optString("quick", "expense"),
            "configured" to config.has("show"))
    }

    fun accept(intent: Intent?) {
        if (intent?.action != OPEN) return
        val id = intent.getIntExtra(KEY, -1)
        val tap = intent.getStringExtra(TAP) ?: return
        intent.removeExtra(TAP)
        if (tap !in taps || providerFor(id) == null) return
        pending = id to tap
        notifyApp()
    }

    init {
        running = this
        channel.setMethodCallHandler { call, result ->
            val id = call.argument<Int>("id") ?: -1
            try {
                when (call.method) {
                    "list" -> result.success(installed().map { selection(it.key, it.value) })
                    "take" -> {
                        val queued = pending
                        pending = null
                        val kind = queued?.let { providerFor(it.first) }
                        if (queued == null || kind == null) result.success(null)
                        else {
                            val (widgetId, tap) = queued
                            val current = currentSnapshot(context.read("data$widgetId"))
                            val rowIndex = tap.removePrefix("row").toIntOrNull() ?: -1
                            val item = current.optJSONArray("rows")?.optJSONObject(rowIndex)?.optString("key") ?: ""
                            result.success(selection(widgetId, kind) + mapOf("tap" to tap, "item" to item))
                        }
                    }
                    "pin" -> {
                        val kind = Panel.valueOf(call.argument<String>("kind")!!)
                        val manager = AppWidgetManager.getInstance(context)
                        result.success(Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                            manager.requestPinAppWidget(ComponentName(context, kind.provider), null, null))
                    }
                    "configure" -> {
                        val panel = providerFor(id) ?: return@setMethodCallHandler result.success(false)
                        val config = JSONObject().put("ref", call.argument<String>("ref"))
                            .put("quick", call.argument<String>("quick"))
                            .put("show", call.argument<Boolean>("show") == true && !prefs.getBoolean("locked", true))
                        prefs.edit().putString("config$id", config.toString()).remove("data$id").apply()
                        update(context, panel, id)
                        result.success(true)
                        notifyApp()
                    }
                    "theme", "reset", "lock" -> {
                        val reset = call.method == "reset"
                        val locked = call.method != "theme" || call.argument<Boolean>("locked") == true
                        val theme = call.argument<String>("theme") ?: prefs.getString("theme", null)
                        if (reset || locked != prefs.getBoolean("locked", true) || theme != prefs.getString("theme", null)) {
                            val edit = prefs.edit()
                            if (reset) {
                                pending = null
                                edit.clear()
                            } else if (locked) {
                                for (key in prefs.all.keys) {
                                    if (key.startsWith("data")) edit.remove(key)
                                    if (key.startsWith("config")) edit.putString(key, context.read(key).put("show", false).toString())
                                }
                            }
                            edit.putBoolean("locked", locked).putString("theme", theme).apply()
                            for ((key, type) in installed()) update(context, type, key)
                        }
                        result.success(null)
                    }
                    "publish" -> {
                        val panel = providerFor(id)
                        val config = context.read("config$id")
                        if (panel != null && config.optString("ref") == call.argument<String>("ref") &&
                            (panel == Panel.Quick || (!prefs.getBoolean("locked", true) && config.optBoolean("show")))) {
                            val snapshot = call.argument<String>("data")
                            if (snapshot != prefs.getString("data$id", null)) {
                                prefs.edit().putString("data$id", snapshot).apply()
                                update(context, panel, id)
                            }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: RuntimeException) {
                result.error("widget", "Não foi possível atualizar o widget.", null)
            }
        }
    }

    fun detach() {
        if (running === this) running = null
        channel.setMethodCallHandler(null)
    }
}
