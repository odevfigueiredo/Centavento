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
import android.text.SpannableString
import android.text.style.TypefaceSpan
import android.view.Gravity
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
    private val allowed: Boolean,
    private val intent: (String) -> PendingIntent
) {
    private val density = context.resources.displayMetrics.density
    private val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
    private val english = theme.optBoolean("en")
    private val style = config.optJSONObject("style") ?: JSONObject()
    private val accent = style.optInt("accent", 0xff89f6c3.toInt())
    private val ink = style.optInt("ink", 0xfff2fff8.toInt())
    private val base = style.optInt("base", 0xff092522.toInt())
    private val tint = style.optInt("tint", 0xff125648.toInt())
    private val light = Color.red(base) > 180
    private val income = if (light) 0xff006449.toInt() else 0xff91fbd1.toInt()
    private val expense = if (light) 0xff962642.toInt() else 0xffffbbbd.toInt()
    private val detail = style.optBoolean("detail", true)
    private val centered = style.optBoolean("centered")
    private val zoom = style.optInt("size", 100).coerceIn(80, 130) / 100f
    private val family = when (style.optString("font")) {
        "serif" -> "serif"
        "mono" -> "monospace"
        "narrow" -> "sans-serif-condensed"
        else -> "sans-serif"
    }
    private val icon = when (style.optString("symbol")) {
        "wallet" -> R.drawable.cv_balance
        "goal" -> R.drawable.cv_goal
        "budget" -> R.drawable.cv_budget
        "calendar" -> R.drawable.cv_next
        "flow" -> R.drawable.cv_flow
        "diamond" -> R.drawable.cv_diamond
        "star" -> R.drawable.cv_star
        "heart" -> R.drawable.cv_heart
        "home" -> R.drawable.cv_home
        "leaf" -> R.drawable.cv_leaf
        "plane" -> R.drawable.cv_plane
        else -> panel.icon
    }
    private fun badge(): Bitmap {
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = accent; alpha = 42 }
        canvas.drawRoundRect(0f, 0f, 96f, 96f, 32f, 32f, paint)
        context.getDrawable(icon)?.mutate()?.apply {
            setTint(accent)
            setBounds(16,16,80,80)
            draw(canvas)
        }
        return bitmap
    }
    private val data = currentSnapshot(snapshot)
    private val defaultTitle by lazy {
        val locale = Configuration(context.resources.configuration).apply {
            setLocale(if (english) Locale.ENGLISH else Locale.forLanguageTag("pt-BR"))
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
        if (single) paint.color = accent
        else paint.shader = LinearGradient(0f, area.bottom, area.right, 0f, base, tint, Shader.TileMode.CLAMP)
        canvas.drawRoundRect(area, radius, radius, paint)
        if (!single && style.optBoolean("art", true)) {
            canvas.save()
            canvas.clipPath(Path().apply { addRoundRect(area, radius, radius, Path.Direction.CW) })
            canvas.translate(area.width() * .90f, area.height() * .24f)
            canvas.rotate(-29f)
            val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = accent; style = Paint.Style.STROKE }
            for (i in 0..10) {
                line.alpha = 55 - i * 4
                val rx = (25f + 8.5f * i) * factor
                val ry = (15f + 5f * i) * factor
                canvas.drawOval(-rx, -ry, rx, ry, line)
            }
            line.style = Paint.Style.FILL
            line.alpha = 230
            fun sparkle(x: Float, y: Float, s: Float) {
                canvas.drawPath(Path().apply {
                    moveTo(x,y-s); quadTo(x,y,x+s,y); quadTo(x,y,x,y+s)
                    quadTo(x,y,x-s,y); quadTo(x,y,x,y-s); close()
                }, line)
            }
            if (w > 185 && h > 105) {
                sparkle(-30f * factor,-9f * factor,5f * factor)
                sparkle(7f * factor,15f * factor,3f * factor)
            }
            canvas.restore()
        }
        if (!single) {
            paint.shader = null
            paint.style = Paint.Style.STROKE
            paint.color = accent
            paint.alpha = 63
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
        val hostW = width.coerceAtLeast(48)
        val hostH = height.coerceAtLeast(48)
        val ratio = when (style.optString("shape")) {
            "wide" -> 2.8f
            "square" -> 1f
            "portrait" -> .8f
            else -> hostW.toFloat() / hostH
        }
        val w = (hostH * ratio).toInt().coerceAtLeast(124).coerceAtMost(hostW)
        val h = (hostW / ratio).toInt().coerceAtLeast(88).coerceAtMost(hostH)
        val quick = panel == Panel.Quick && allowed
        val single = quick && w < 110
        val view = RemoteViews(context.packageName, R.layout.cv_widget)
        fun show(id: Int, enabled: Boolean) = view.setViewVisibility(id, if (enabled) View.VISIBLE else View.GONE)
        fun text(id: Int, label: String, color: Int, size: Float) {
            val styled = id == R.id.cv_value || quick
            val content = if (styled && label.isNotEmpty()) SpannableString(label).apply {
                setSpan(TypefaceSpan(family), 0, length, 0)
            } else label
            view.setTextViewText(id, content)
            view.setTextColor(id, color)
            view.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_SP, size)
        }
        fun tap(id: Int, action: String) = view.setOnClickPendingIntent(id, intent(action))
        fun dp(n: Int) = (n * density).toInt()
        val dx = dp((hostW - w) / 2)
        val dy = dp((hostH - h) / 2)
        view.setViewPadding(R.id.cv_root, dx, dy, dx, dy)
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
        val customShortcut = single && style.optString("symbol", "auto") != "auto"
        show(R.id.cv_single, customShortcut)
        show(R.id.cv_buttons, quick && !customShortcut)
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
            val names = detail && h >= 58 * scale * zoom && w / count >= 85 * scale * zoom
            for ((i, id) in ids.withIndex()) {
                show(id, i < count)
                if (i >= count) continue
                val index = if (single) actions.indexOf(config.optString("quick"))
                    .takeIf { it == 1 || (it == 2 && data.optBoolean("transfer")) } ?: 0 else i
                if (customShortcut) {
                    val inset = dp((minOf(w, h) * .24f).toInt())
                    view.setViewPadding(R.id.cv_single, inset, inset, inset, inset)
                    view.setImageViewResource(R.id.cv_single, icon)
                    view.setInt(R.id.cv_single, "setColorFilter", base)
                    view.setContentDescription(R.id.cv_single, labels[index])
                    tap(R.id.cv_single, actions[index])
                    return view
                }
                val symbol = if (single && index == 0) "+" else symbols[index]
                val line = if (names && !single) symbol + "\n" + labels[index] else symbol
                text(id, line, if (single) base else listOf(expense, income, accent)[index],
                    if (names && !single) 14f * zoom else 24f * zoom / scale.coerceAtMost(2f))
                view.setContentDescription(id, labels[index])
                tap(id, actions[index])
            }
            return view
        }

        val configured = config.has("show")
        val ready = visible && data.has("value") && !data.optBoolean("missing")
        val target = if (!allowed || !configured || !visible || data.optBoolean("missing")) "settings" else "open"
        val fullTitle = data.optString("title").ifEmpty { defaultTitle }
        val value = when {
            !allowed -> "Centavento Plus"
            !configured || data.optBoolean("missing") -> tr("Configurar", "Set up")
            !visible -> tr("Abrir no app", "Open in app")
            !ready -> tr("Atualizar", "Refresh")
            else -> data.getString("value")
        }
        val measure = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.create(family, Typeface.BOLD) }
        fun fits(label: String, sp: Float, max: Int): Boolean {
            measure.textSize = sp * scale
            return measure.measureText(label) + 3 <= max
        }
        val rows = data.optJSONArray("rows")
        val rowHeight = maxOf(48, (24 * scale).toInt())
        val flow = panel == Panel.Flow
        val large = space > 88 * scale && (!flow || space >= 65 * scale + 2 * rowHeight)
        val maxSize = ((if (large) 30 else 18) * zoom).toInt()
        val valueHeight = (maxSize * 1.28f).toInt() + 2
        val hasTitle = space >= maxOf(30f, 21f * scale) + valueHeight * scale
        val minimumRows = if (flow) 2 else if ((rows?.length() ?: 0) > 0) 1 else 0
        val action = hasTitle && !centered && ready && room >= 222 * scale &&
            space >= 48 + (valueHeight + 19) * scale + minimumRows * rowHeight
        val titleHeight = if (!hasTitle) 0 else if (action) 48 else maxOf(30, (21 * scale).toInt())
        val titleRoom = room - if (action) 56 else 0
        val title = if (fits(fullTitle, 14f, titleRoom)) fullTitle
            else data.optString("shortTitle").ifEmpty { fullTitle }
        val size = (maxSize downTo 12).firstOrNull { fits(value, it.toFloat(), room) }
        val display = if (!allowed && !hasTitle) "Plus" else if (!ready && !hasTitle) title else if (size == null) tr("Ver no app","Open app") else value
        val numberColor = when (data.optString("tone")) {
            "out" -> expense
            "in" -> income
            else -> if (ready) ink else accent
        }
        tap(R.id.cv_root, target)
        show(R.id.cv_heading, hasTitle)
        val showIcon = titleRoom >= 92 && space >= 30 + valueHeight * scale
        show(R.id.cv_icon, showIcon)
        if (showIcon) view.setImageViewBitmap(R.id.cv_icon, badge())
        val gravity = if (centered) Gravity.CENTER else Gravity.START or Gravity.CENTER_VERTICAL
        for (id in intArrayOf(R.id.cv_value, R.id.cv_title, R.id.cv_note))
            view.setInt(id, "setGravity", gravity)
        text(R.id.cv_title, title, ink, 14f)
        show(R.id.cv_action, action)
        if (action) {
            val balance = panel == Panel.Balance
            view.setImageViewResource(R.id.cv_action, if (balance) R.drawable.cv_eye else R.drawable.cv_tune)
            view.setInt(R.id.cv_action, "setColorFilter", accent)
            view.setContentDescription(R.id.cv_action, if (balance) tr("Ocultar","Hide") else tr("Ajustar","Edit"))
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
        val showNote = detail && ready && note.isNotBlank() && remaining - reserve >= 19 * scale
        if (showNote) remaining -= (19 * scale).toInt()
        val count = if (detail && ready && room >= 164 * scale && (!flow || remaining >= 2 * rowHeight))
            minOf(3, rows?.length() ?: 0, (remaining / rowHeight).coerceAtLeast(0)) else 0
        show(R.id.cv_note, showNote)
        if (showNote) text(R.id.cv_note, note, accent, 12f)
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
