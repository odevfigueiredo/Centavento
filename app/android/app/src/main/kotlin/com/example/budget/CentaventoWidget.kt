package br.com.jonatha.lume

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.pm.PackageManager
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
    Goal(GoalWidget::class.java, R.string.cv_goal, R.drawable.cv_goal),
    Upcoming(UpcomingWidget::class.java, R.string.cv_upcoming, R.drawable.cv_upcoming),
    Budget(BudgetWidget::class.java, R.string.cv_budget, R.drawable.cv_budget),
    Due(DueWidget::class.java, R.string.cv_due, R.drawable.cv_due),
    Flow(FlowWidget::class.java, R.string.cv_flow, R.drawable.cv_flow),
    WeekChart(WeekChartWidget::class.java, R.string.cv_week_chart, R.drawable.cv_flow),
    MonthChart(MonthChartWidget::class.java, R.string.cv_month_chart, R.drawable.cv_flow),
    Review(ReviewWidget::class.java, R.string.cv_review, R.drawable.cv_review),
    Next(NextWidget::class.java, R.string.cv_next, R.drawable.cv_next),
    Late(LateWidget::class.java, R.string.cv_late, R.drawable.cv_late),
    Today(TodayWidget::class.java, R.string.cv_today, R.drawable.cv_today);

    val placements get() = widgetSizes.getValue(this)
    fun ids(context: Context): List<Int> = placements.values.flatMap { receiver ->
        AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, receiver)).asList()
    }
}

class QuickWidget : CentaventoWidget(Panel.Quick)
class BalanceWidget : CentaventoWidget(Panel.Balance)
class GoalWidget : CentaventoWidget(Panel.Goal)
class UpcomingWidget : CentaventoWidget(Panel.Upcoming)
class BudgetWidget : CentaventoWidget(Panel.Budget)
class DueWidget : CentaventoWidget(Panel.Due)
class FlowWidget : CentaventoWidget(Panel.Flow)
class ReviewWidget : CentaventoWidget(Panel.Review)
class NextWidget : CentaventoWidget(Panel.Next)
class LateWidget : CentaventoWidget(Panel.Late)
class TodayWidget : CentaventoWidget(Panel.Today)

internal const val OPEN = "br.com.jonatha.lume.WIDGET"
private const val HIDE = "br.com.jonatha.lume.HIDE"
private const val CHART = "br.com.jonatha.lume.TOGGLE_CHART"
internal const val KEY = "widgetId"
internal const val TAP = "tap"
private val taps = listOf("open", "settings", "expense", "income", "transfer", "row0", "row1", "row2")

private fun Context.store() = getSharedPreferences("centavento.panels.v1", Context.MODE_PRIVATE)
private fun Context.read(key: String) = JSONObject(store().getString(key, null) ?: "{}")
private fun Context.clearPanel(id: Int) {
    store().edit().remove("data$id").remove("config$id").apply()
}

private fun Context.plus() = store().getLong("plusUntil", 0L) > System.currentTimeMillis() / 1000

// Hide unused Plus providers in the system picker. Never discard a placement
// on downgrade. An installed tile becomes an inert, data-free Plus shortcut.
private fun Context.syncProviders() {
    val enabled = plus()
    for (kind in Panel.values()) for (receiver in kind.placements.values) {
        if (receiver == BalanceWidget::class.java) continue
        val component = ComponentName(this, receiver)
        val state = if (enabled || AppWidgetManager.getInstance(this).getAppWidgetIds(component).isNotEmpty())
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        if (packageManager.getComponentEnabledSetting(component) != state) {
            packageManager.setComponentEnabledSetting(component, state, PackageManager.DONT_KILL_APP)
        }
    }
}

private fun Context.enforcePlan() {
    val store = store()
    val paid = plus()
    val edit = store.edit()
    if (!paid) {
        for (kind in Panel.values()) for (id in kind.ids(this)) {
            val config = read("config$id")
            if (kind != Panel.Balance || AppWidgetManager.getInstance(this).getAppWidgetInfo(id)?.provider !=
                ComponentName(this, BalanceWidget::class.java)) {
                edit.remove("data$id")
            } else if (config.optString("ref") != store.getString("primary", "")) {
                // Changing accounts needs fresh consent to show the balance.
                edit.remove("data$id").remove("config$id")
            }
        }
        edit.putLong("plusUntil", 0L).apply()
    }
    syncProviders()
    val alarm = getSystemService(Context.ALARM_SERVICE) as AlarmManager
    val event = PendingIntent.getBroadcast(this, 0, Intent(this, WidgetExpiry::class.java),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    alarm.cancel(event)
    val until = store.getLong("plusUntil", 0L)
    if (paid && until < 253402300799L)
        alarm.setAndAllowWhileIdle(AlarmManager.RTC, until * 1000L, event)
    for (kind in Panel.values()) for (id in kind.ids(this)) update(this, kind, id)
}

class WidgetExpiry : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = context.enforcePlan()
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
        if (!context.plus()) context.syncProviders()
        WidgetBridge.notifyApp()
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != HIDE && intent.action != CHART) return super.onReceive(context, intent)
        val id = intent.getIntExtra(KEY, -1)
        if (id !in panel.ids(context)) return
        if (intent.action == CHART) {
            if (panel != Panel.WeekChart && panel != Panel.MonthChart) return
            val prefs = context.store()
            val config = context.read("config$id")
            if (context.plus() && config.optBoolean("show") && !prefs.getBoolean("locked", true) &&
                currentSnapshot(context.read("data$id")).has("incoming")) {
                config.put("chartIncome", !config.optBoolean("chartIncome"))
                prefs.edit().putString("config$id", config.toString()).apply()
            }
            update(context, panel, id)
            return
        }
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
    val paid = context.plus()
    val allowed = paid || (panel == Panel.Balance &&
        manager.getAppWidgetInfo(id)?.provider == ComponentName(context, BalanceWidget::class.java))
    if (!paid) config.remove("style")
    val visible = allowed && config.optBoolean("show") && !prefs.getBoolean("locked", true) &&
        (paid || config.optString("ref") == prefs.getString("primary", ""))
    val data = if (visible || (paid && panel == Panel.Quick)) context.read("data$id") else JSONObject()
    val card = PanelView(context, panel, context.read("theme"), config, data, visible, allowed) { tap ->
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        if (tap == "hide" || tap == "chart") {
            val receiver = manager.getAppWidgetInfo(id)?.provider ?: ComponentName(context, panel.provider)
            val hide = Intent(if (tap == "chart") CHART else HIDE).setComponent(receiver).putExtra(KEY, id)
            PendingIntent.getBroadcast(context, id, hide, flags)
        } else {
            // Only an explicit, private tap target needs the launcher's source
            // bounds. Editing, hiding and direct navigation stay immutable.
            val detect = paid && tap != "settings"
            val target = if (detect) WidgetTapActivity::class.java else MainActivity::class.java
            val open = Intent(context, target).setAction(OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(KEY, id).putExtra(TAP, tap)
            val mode = if (!detect) flags else PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            PendingIntent.getActivity(context, id * 10 + taps.indexOf(tap), open, mode)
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
        return Panel.values().firstOrNull { p ->
            p.placements.values.any { component == ComponentName(context, it) }
        }
    }

    private fun allowsId(panel: Panel, id: Int): Boolean = context.plus() ||
        (panel == Panel.Balance && AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider ==
            ComponentName(context, BalanceWidget::class.java))

    private fun selection(id: Int, panel: Panel): Map<String, Any> {
        val config = context.read("config$id")
        val provider = AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider
        val grid = panel.placements.entries.firstOrNull { ComponentName(context, it.value) == provider }?.key.orEmpty()
        return mapOf("id" to id, "kind" to panel.name, "grid" to grid, "ref" to config.optString("ref"),
            "show" to config.optBoolean("show"), "quick" to config.optString("quick", "expense"),
            "style" to if (context.plus()) config.optJSONObject("style")?.let { style ->
                style.keys().asSequence().associateWith { style.get(it) }
            } ?: emptyMap<String, Any>() else emptyMap<String, Any>(),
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
        // An app update may add new receivers to an existing Plus session.
        context.syncProviders()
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
                            result.success(selection(widgetId, kind) + mapOf("tap" to tap, "item" to item,
                                "chartIncome" to context.read("config$widgetId").optBoolean("chartIncome")))
                        }
                    }
                    "pin" -> {
                        val kind = Panel.valueOf(call.argument<String>("kind")!!)
                        val manager = AppWidgetManager.getInstance(context)
                        val grid = call.argument<String>("grid")
                        val receiver = if (grid == null) kind.provider else kind.placements[grid]
                        result.success(receiver != null && (context.plus() || receiver == BalanceWidget::class.java) &&
                            Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                            manager.requestPinAppWidget(ComponentName(context, receiver), null, null))
                    }
                    "configure" -> {
                        val panel = providerFor(id) ?: return@setMethodCallHandler result.success(false)
                        val ref = call.argument<String>("ref")
                        if (!allowsId(panel, id) || (!context.plus() && ref != prefs.getString("primary", "")))
                            return@setMethodCallHandler result.success(false)
                        val config = JSONObject().put("ref", ref)
                            .put("quick", call.argument<String>("quick"))
                            .put("show", call.argument<Boolean>("show") == true && !prefs.getBoolean("locked", true))
                        if (context.plus()) {
                            call.argument<Map<String, Any>>("style")?.let { config.put("style", JSONObject(it)) }
                        }
                        prefs.edit().putString("config$id", config.toString()).remove("data$id").apply()
                        update(context, panel, id)
                        result.success(true)
                        notifyApp()
                    }
                    "theme", "reset", "lock" -> {
                        val reset = call.method == "reset"
                        val locked = call.method != "theme" || call.argument<Boolean>("locked") == true
                        val theme = call.argument<String>("theme") ?: prefs.getString("theme", null)
                        val previous = prefs.getLong("plusUntil", 0L)
                        val until = if (reset) 0L else call.argument<Number>("plusUntil")?.toLong() ?: previous
                        val primary = call.argument<String>("primary") ?: prefs.getString("primary", "")
                        if (reset || until != previous || !prefs.contains("plusUntil") ||
                            primary != prefs.getString("primary", "") || locked != prefs.getBoolean("locked", true) ||
                            theme != prefs.getString("theme", null)) {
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
                            edit.putBoolean("locked", locked).putString("theme", theme)
                                .putLong("plusUntil", until).putString("primary", if (reset) "" else primary).apply()
                            context.enforcePlan()
                        }
                        result.success(null)
                    }
                    "publish" -> {
                        val panel = providerFor(id)
                        val config = context.read("config$id")
                        if (panel != null && allowsId(panel, id) &&
                            (context.plus() || config.optString("ref") == prefs.getString("primary", "")) &&
                            config.optString("ref") == call.argument<String>("ref") &&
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
