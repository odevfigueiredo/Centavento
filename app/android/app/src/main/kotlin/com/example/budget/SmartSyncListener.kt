package br.com.jonatha.lume

import android.app.Notification
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** One worker for the listener and Flutter, including when no Activity is alive. */
internal object SmartSyncRuntime {
    private val worker = ThreadPoolExecutor(
        0, 1, 20L, TimeUnit.SECONDS, LinkedBlockingQueue()
    ) { task -> Thread(task, "centavento-smart-sync") }
    private val main = Handler(Looper.getMainLooper())
    private var storage: SmartSyncStore? = null
    @Volatile var connected = false
    @Volatile var accepting: Set<String>? = null
    val unavailable = AtomicBoolean()
    var bridge: SmartSyncBridge? = null

    fun changed() {
        main.post { bridge?.pending() }
    }

    fun run(context: Context, failure: () -> Unit = {}, action: (SmartSyncStore) -> Unit) {
        val app = context.applicationContext
        worker.execute {
            try {
                val store = storage ?: SmartSyncStore(app).also { storage = it }
                action(store)
            } catch (_: Exception) {
                // Platform exceptions may contain data from the notification. Never log them.
                unavailable.set(true)
                failure()
            }
        }
    }

    fun component(context: Context) = ComponentName(context, SmartSyncListener::class.java)

    fun granted(context: Context): Boolean = runCatching {
        val target = component(context)
        if (Build.VERSION.SDK_INT >= 27) {
            context.getSystemService(NotificationManager::class.java).isNotificationListenerAccessGranted(target)
        } else {
            Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
                ?.split(':')?.any { ComponentName.unflattenFromString(it) == target } == true
        }
    }.getOrDefault(false)

    fun rebind(context: Context) {
        if (Build.VERSION.SDK_INT >= 24 && !connected && granted(context)) {
            runCatching { NotificationListenerService.requestRebind(component(context)) }
        }
    }

    @Suppress("DEPRECATION")
    fun apps(context: Context): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val packages = context.packageManager
        val sms = Telephony.Sms.getDefaultSmsPackage(context)
        return packages.queryIntentActivities(intent, 0).asSequence()
            .map { it.activityInfo.applicationInfo }
            .filter { it.enabled && it.packageName != context.packageName && it.packageName != sms }
            .distinctBy { it.packageName }
            .map { mapOf("package" to it.packageName, "name" to it.loadLabel(packages).toString().take(96)) }
            .sortedBy { it["name"] }.toList()
    }

    fun sources(config: SmartSyncSettings) {
        accepting = if (config.enabled) config.pins.keys else emptySet()
    }
}

class SmartSyncListener : NotificationListenerService() {
    private val queued = AtomicInteger()

    override fun onListenerConnected() {
        super.onListenerConnected()
        SmartSyncRuntime.connected = true
        SmartSyncRuntime.run(this) { store ->
            SmartSyncRuntime.sources(store.settings)
            SmartSyncRuntime.changed()
        }
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        SmartSyncRuntime.connected = false
        SmartSyncRuntime.changed()
        SmartSyncRuntime.run(this) { store ->
            if (store.settings.enabled) SmartSyncRuntime.rebind(applicationContext)
        }
    }

    override fun onDestroy() {
        SmartSyncRuntime.connected = false
        SmartSyncRuntime.changed()
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val source = sbn.packageName ?: return
        if (!SmartSyncRuntime.connected || source == packageName ||
            sbn.user != Process.myUserHandle() || SmartSyncRuntime.accepting?.contains(source) == false
        ) return
        // Do not accumulate an unbounded backlog of Android notification objects.
        if (queued.incrementAndGet() > 64) {
            queued.decrementAndGet()
            SmartSyncRuntime.unavailable.set(true)
            return
        }
        SmartSyncRuntime.run(this, failure = { queued.decrementAndGet() }) { store ->
            capture(store, sbn, source)
            queued.decrementAndGet()
        }
    }

    private fun capture(store: SmartSyncStore, sbn: StatusBarNotification, source: String) {
        val config = store.settings
        val pinned = config.pins[source] ?: return
        if (!config.enabled || !SmartSyncRuntime.granted(this)) return
        if (!SmartSyncPolicy.allowed(
                config.enabled, true, packageName, source, pinned, SmartSyncIdentity.signer(this, source)
            )
        ) {
            store.discard()
            return
        }
        val event = sbn.notification
        if ((event.flags and Notification.FLAG_GROUP_SUMMARY) != 0 ||
            event.category == Notification.CATEGORY_MESSAGE ||
            event.category == Notification.CATEGORY_EMAIL ||
            event.extras.containsKey(Notification.EXTRA_MESSAGES)
        ) {
            store.discard()
            return
        }
        // Inspect only the standard, visible text fields. Never inspect remote
        // views, actions, intents, channels, images, or message history.
        val extras = event.extras
        fun value(name: String) = extras.getCharSequence(name)?.toString()?.trim().orEmpty()
        val title = value(Notification.EXTRA_TITLE)
        val shortText = value(Notification.EXTRA_TEXT)
        val expanded = value(Notification.EXTRA_BIG_TEXT)
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
        if (lines != null && lines.size > 1) {
            // A bundle of separate events must not become a single transaction.
            store.discard()
            return
        }
        val body = expanded.ifBlank { shortText }.ifBlank { lines?.firstOrNull()?.toString().orEmpty() }
        val combined = "$title $body"
        if (!SmartSyncPolicy.financial(combined) ||
            (shortText != body && !SmartSyncPolicy.financial("$combined $shortText"))
        ) {
            store.discard()
            return
        }
        val key = SmartSyncPolicy.hash(source + ":" + sbn.key)
        if (store.enqueue(source, key, sbn.postTime, title, body)) {
            SmartSyncRuntime.changed()
            if (config.notifyDetected) SmartSyncAlerts.send(this, config, null)
        }
    }
}
