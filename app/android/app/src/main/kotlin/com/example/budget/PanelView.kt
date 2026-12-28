package br.com.jonatha.lume

import android.app.PendingIntent
import android.appwidget.AppWidgetManager.*
import android.content.Context
import android.content.res.Configuration
import android.graphics.*
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

// Use the same calendar snapshot when drawing the rows and handling their taps.
internal fun currentSnapshot(snapshot: JSONObject): JSONObject {
    val day = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date())
    if (snapshot.optString("until").let { it.isEmpty() || day < it }) return snapshot
    return snapshot.optJSONObject("next")?.takeIf { day < it.optString("until") } ?: JSONObject()
}

internal class PanelView(
    private val context: Context,
    private val panel: Panel,
    theme: JSONObject,
    private val config: JSONObject,
    snapshot: JSONObject,
    private val visible: Boolean,
    private val intent: (String) -> PendingIntent
) {
    private val density = context.resources.displayMetrics.density
    private val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
    private val english = theme.optBoolean("en")
    private val seed = theme.optInt("seed", 0xff18d78b.toInt())
    private val accent = theme.optInt("accent", seed)
    private val ink = theme.optInt("ink", Color.WHITE)
    private val soft = theme.optInt("soft", 0xffc1cfca.toInt())
    private val base = theme.optInt("base", 0xff101515.toInt())
    private val tint = theme.optInt("tint", 0xff10352b.toInt())
    private val income = theme.optInt("in", 0xff5ee5b0.toInt())
    private val expense = theme.optInt("out", 0xffff8d9e.toInt())
    private val border = theme.optBoolean("border", true)
    private val onSeed = theme.optInt("onSeed", Color.BLACK)
    private val data = currentSnapshot(snapshot)
    private val defaultTitle by lazy {
        val locale = Configuration(context.resources.configuration).apply {
            setLocale(if (english) Locale.ENGLISH else Locale("pt", "BR"))
        }
        context.createConfigurationContext(locale).getString(panel.title)
    }

    private fun tr(pt: String, en: String) = if (english) en else pt

    // Use the host's actual size list on Android 12+. Earlier launchers expose
    // the min/max pairs in portrait and landscape orientation.
    @Suppress("DEPRECATION")
    fun layout(options: Bundle): RemoteViews {
        if (Build.VERSION.SDK_INT >= 31) {
            val sizes = options.getParcelableArrayList<SizeF>(OPTION_APPWIDGET_SIZES)
                ?.distinct()?.filter { it.width > 0 && it.height > 0 }?.take(8)
            if (!sizes.isNullOrEmpty()) return RemoteViews(sizes.associateWith {
                render(it.width.toInt(), it.height.toInt())
            })
        }
        val w = options.getInt(OPTION_APPWIDGET_MIN_WIDTH, 150)
        val h = options.getInt(OPTION_APPWIDGET_MAX_HEIGHT, 96)
        val wide = options.getInt(OPTION_APPWIDGET_MAX_WIDTH, w)
        val low = options.getInt(OPTION_APPWIDGET_MIN_HEIGHT, h)
        return RemoteViews(render(wide, low), render(w, h))
    }

    private fun background(w: Int, h: Int, single: Boolean): Bitmap {
        // A small stretched background keeps text and all tap targets native.
        val factor = minOf(1f, 320f / maxOf(w, h))
        val image = Bitmap.createBitmap((w * factor).toInt().coerceAtLeast(1),
            (h * factor).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(image)
        val area = RectF(.6f, .6f, image.width - .6f, image.height - .6f)
        val radius = minOf(23f * factor, area.height() / 2, area.width() / 2)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        if (single) paint.color = seed
        else paint.shader = LinearGradient(0f, area.bottom, area.right, 0f, base, tint, Shader.TileMode.CLAMP)
        canvas.drawRoundRect(area, radius, radius, paint)
        if (border && !single) {
            paint.shader = null
            paint.style = Paint.Style.STROKE
            paint.color = accent
            paint.alpha = 120
            paint.strokeWidth = 1.1f
            canvas.drawRoundRect(area, radius, radius, paint)
        }
        return image
    }

    private fun bar(percent: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(300, 10, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.color = ink
        paint.alpha = 35
        canvas.drawRoundRect(0f, 0f, 300f, 10f, 5f, 5f, paint)
        paint.color = if (percent > 100) expense else accent
        canvas.drawRoundRect(0f, 0f, percent.coerceIn(0, 100) * 3f, 10f, 5f, 5f, paint)
        return bitmap
    }

    private fun render(width: Int, height: Int): RemoteViews {
        val w = width.coerceAtLeast(48)
        val h = height.coerceAtLeast(48)
        val quick = panel == Panel.Quick
        val single = quick && w < 110
        val view = RemoteViews(context.packageName, R.layout.cv_widget)
        fun show(id: Int, enabled: Boolean) = view.setViewVisibility(id, if (enabled) View.VISIBLE else View.GONE)
        fun text(id: Int, label: String, color: Int, size: Float) {
            view.setTextViewText(id, label)
            view.setTextColor(id, color)
            view.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_SP, size)
        }
        fun tap(id: Int, action: String) = view.setOnClickPendingIntent(id, intent(action))
        fun dp(n: Int) = (n * density).toInt()
        val px = if (quick) 0 else if (w < 180) 11 else 16
        val py = when {
            quick -> 0
            h < 80 -> 2
            h < 130 || data.has("rows") -> 7
            else -> 12
        }
        // Some launchers include the host's 8dp inset on each side in SizeF.
        // Reserve it for text fitting without adding a second visible margin.
        val room = w - px * 2 - 16
        val space = h - py * 2 - 16
        val rowIds = intArrayOf(R.id.cv_row1, R.id.cv_row2, R.id.cv_row3)
        val labelIds = intArrayOf(R.id.cv_label1, R.id.cv_label2, R.id.cv_label3)
        val amountIds = intArrayOf(R.id.cv_money1, R.id.cv_money2, R.id.cv_money3)
        view.setViewPadding(R.id.cv_body, dp(px), dp(py), dp(px), dp(py))
        view.setImageViewBitmap(R.id.cv_back, background(w, h, single))
        show(R.id.cv_buttons, quick)
        for (i in rowIds.indices) {
            show(rowIds[i], false)
            view.setTextViewText(labelIds[i], "")
            view.setTextViewText(amountIds[i], "")
        }
        view.setTextViewText(R.id.cv_note, "")
        if (quick) {
            for (id in intArrayOf(R.id.cv_heading, R.id.cv_value, R.id.cv_bar, R.id.cv_note)) show(id, false)
            val ids = listOf(R.id.cv_expense, R.id.cv_income, R.id.cv_transfer)
            val actions = listOf("expense", "income", "transfer")
            val labels = listOf(tr("Despesa","Expense"), tr("Receita","Income"), tr("Transferir","Transfer"))
            val symbols = listOf("↗", "↙", "⇄")
            val count = if (single) 1 else if (w >= 200 && data.optBoolean("transfer")) 3 else 2
            val names = h >= 58 * scale && w / count >= 78 * scale
            for ((i, id) in ids.withIndex()) {
                show(id, i < count)
                if (i >= count) continue
                val index = if (single) actions.indexOf(config.optString("quick"))
                    .takeIf { it == 1 || (it == 2 && data.optBoolean("transfer")) } ?: 0 else i
                val symbol = if (single && index == 0) "+" else symbols[index]
                val line = if (names && !single) symbol + "\n" + labels[index] else symbol
                text(id, line, if (single) onSeed else listOf(expense, income, accent)[index],
                    if (names && !single) 14f else 24f / scale.coerceAtMost(2f))
                view.setContentDescription(id, labels[index])
                tap(id, actions[index])
            }
            return view
        }

        val configured = config.has("show")
        val ready = visible && data.has("value") && !data.optBoolean("missing")
        val target = if (!configured || data.optBoolean("missing")) "settings" else "open"
        val fullTitle = data.optString("title").ifEmpty { defaultTitle }
        val value = when {
            !configured || data.optBoolean("missing") -> tr("Configurar", "Set up")
            !visible -> tr("Abrir no app", "Open in app")
            !ready -> tr("Atualizar", "Refresh")
            else -> data.getString("value")
        }
        val measure = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD }
        fun fits(label: String, sp: Float, max: Int): Boolean {
            measure.textSize = sp * scale
            return measure.measureText(label) + 3 <= max
        }
        val rows = data.optJSONArray("rows")
        val rowHeight = maxOf(48, (24 * scale).toInt())
        val flow = panel == Panel.Flow
        val hasTitle = space >= 44 * scale
        val valueHeight = if (space > 108 * scale && (!flow || space >= 60 * scale + 2 * rowHeight)) 37 else 24
        val minimumRows = if (flow) 2 else if ((rows?.length() ?: 0) > 0) 1 else 0
        val action = ready && room >= 222 * scale &&
            space >= 48 + (valueHeight + 19) * scale + minimumRows * rowHeight
        val titleHeight = if (!hasTitle) 0 else if (action) 48 else (21 * scale).toInt()
        val titleRoom = room - if (action) 56 else 0
        val title = if (fits(fullTitle, 14f, titleRoom)) fullTitle
            else data.optString("shortTitle").ifEmpty { fullTitle }
        val maxSize = if (valueHeight == 37) 28 else 18
        val size = (maxSize downTo 12).firstOrNull { fits(value, it.toFloat(), room) }
        val display = if (!ready && !hasTitle) title else if (size == null) tr("Ver no app","Open app") else value
        val numberColor = when (data.optString("tone")) {
            "out" -> expense
            "in" -> income
            else -> if (ready) ink else accent
        }
        tap(R.id.cv_root, target)
        show(R.id.cv_heading, hasTitle)
        show(R.id.cv_icon, room >= 130 * scale && fits(title, 14f, titleRoom - 27))
        view.setImageViewResource(R.id.cv_icon, panel.icon)
        view.setInt(R.id.cv_icon, "setColorFilter", accent)
        text(R.id.cv_title, title, ink, 14f)
        show(R.id.cv_action, action)
        if (action) {
            val balance = panel == Panel.Balance
            text(R.id.cv_action, if (balance) tr("Ocultar","Hide") else tr("Ajustar","Edit"), accent, 13f)
            tap(R.id.cv_action, if (balance) "hide" else "settings")
        }
        text(R.id.cv_value, display, numberColor, if (!ready || size == null) 14f else size.toFloat())
        view.setContentDescription(R.id.cv_value, if (ready) "$fullTitle · $value" else display)
        var remaining = space - titleHeight - (valueHeight * scale).toInt()
        val progress = ready && data.has("progress") && remaining >= 23
        show(R.id.cv_bar, progress)
        if (progress) {
            view.setImageViewBitmap(R.id.cv_bar, bar(data.getInt("progress")))
            remaining -= 18
        }
        val note = data.optString("note")
        val reserve = if (flow && remaining >= 2 * rowHeight) 2 * rowHeight else 0
        val showNote = ready && note.isNotBlank() && remaining - reserve >= 19 * scale
        if (showNote) remaining -= (19 * scale).toInt()
        val count = if (ready && room >= 164 * scale && (!flow || remaining >= 2 * rowHeight))
            minOf(3, rows?.length() ?: 0, (remaining / rowHeight).coerceAtLeast(0)) else 0
        show(R.id.cv_note, showNote)
        if (showNote) text(R.id.cv_note, note, soft, 12f)
        for (i in 0 until count) {
            val row = rows!!.getJSONObject(i)
            val amount = row.optString("amount")
            val color = when (row.optString("tone")) {
                "in" -> income
                "out" -> expense
                else -> accent
            }
            show(rowIds[i], true)
            text(labelIds[i], row.getString("name"), ink, 13f)
            text(amountIds[i], if (fits(amount, 14f, room * 2 / 3)) amount else "›", color, 14f)
            tap(rowIds[i], "row$i")
        }
        return view
    }
}
