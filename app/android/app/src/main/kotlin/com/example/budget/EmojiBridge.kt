package br.com.jonatha.lume

import android.content.res.Configuration
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.widget.FrameLayout
import androidx.appcompat.app.AlertDialog
import androidx.emoji2.emojipicker.EmojiPickerView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Show Android's emoji grid without depending on the selected IME's layout. */
internal class EmojiBridge(private val activity: MainActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "centavento/emoji")
    private var dialog: AlertDialog? = null

    init {
        channel.setMethodCallHandler { call, reply ->
            if (call.method != "pick") {
                reply.notImplemented()
            } else if (activity.isFinishing || activity.isDestroyed || dialog != null) {
                reply.error("unavailable", null, null)
            } else {
                try {
                    open(reply, call.argument<Boolean>("dark") == true, call.argument<String>("locale"))
                } catch (_: RuntimeException) {
                    dialog?.setOnDismissListener(null)
                    dialog?.dismiss()
                    dialog = null
                    reply.error("unavailable", null, null)
                }
            }
        }
    }

    private fun open(reply: MethodChannel.Result, dark: Boolean, locale: String?) {
        val theme = if (dark) androidx.appcompat.R.style.Theme_AppCompat_Dialog_Alert
            else androidx.appcompat.R.style.Theme_AppCompat_Light_Dialog_Alert
        val wrapper = ContextThemeWrapper(activity, theme)
        if (!locale.isNullOrBlank()) {
            wrapper.applyOverrideConfiguration(Configuration().apply {
                setLocale(Locale.forLanguageTag(locale))
            })
        }
        val builder = AlertDialog.Builder(wrapper, theme)
        val context = builder.context
        val metrics = context.resources.displayMetrics
        val height = minOf((380 * metrics.density).toInt(), (metrics.heightPixels * .55f).toInt())
        val frame = FrameLayout(context).apply { minimumHeight = height }
        val sheet = builder.setView(frame)
            .setNegativeButton(android.R.string.cancel, null)
            .create()
        var selection: String? = null
        // The picker caches cell dimensions at its first layout. Wait for the
        // dialog's actual size before the grid and its header spans are built.
        frame.addOnLayoutChangeListener { _, left, top, right, bottom, _, _, _, _ ->
            val width = right - left
            val available = bottom - top
            if (width > 0 && available > 0 && frame.childCount == 0) {
                frame.post {
                    if (frame.isAttachedToWindow && frame.childCount == 0) {
                        val picker = EmojiPickerView(context).apply {
                            emojiGridColumns = (width / (46 * metrics.density)).toInt().coerceIn(5, 9)
                            setOnEmojiPickedListener {
                                selection = it.emoji
                                sheet.dismiss()
                            }
                        }
                        frame.addView(picker, FrameLayout.LayoutParams(width, available, Gravity.CENTER))
                    }
                }
            }
        }
        sheet.setOnDismissListener {
            dialog = null
            reply.success(selection)
        }
        dialog = sheet
        sheet.show()
    }

    fun detach() {
        dialog?.dismiss()
        dialog = null
        channel.setMethodCallHandler(null)
    }
}
