package br.com.jonatha.lume

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class SmartSyncBridge(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
    private val requestPermission: () -> Unit
) {
    private val channel = MethodChannel(messenger, "centavento/smart_sync")
    private val app = activity.applicationContext
    private var permission: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(::handle)
        SmartSyncRuntime.bridge = this
    }

    fun detach() {
        channel.setMethodCallHandler(null)
        if (SmartSyncRuntime.bridge === this) SmartSyncRuntime.bridge = null
        permissionResult(false)
    }

    fun permissionResult(allowed: Boolean) {
        permission?.success(allowed && SmartSyncAlerts.canNotify(app))
        permission = null
    }

    fun pending() = channel.invokeMethod("pending", null)

    private fun openSettings(): Boolean {
        if (Build.VERSION.SDK_INT >= 30) {
            val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(
                    Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                    SmartSyncRuntime.component(app).flattenToString()
                )
            if (runCatching { activity.startActivity(detail) }.isSuccess) return true
        }
        return runCatching {
            activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
        }.isSuccess
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openSettings" -> result.success(openSettings())
            "requestNotifications" -> when {
                permission != null -> result.success(false)
                Build.VERSION.SDK_INT >= 33 &&
                    app.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED -> {
                    permission = result
                    runCatching { requestPermission() }.onFailure { permissionResult(false) }
                }
                else -> result.success(SmartSyncAlerts.canNotify(app))
            }
            else -> SmartSyncRuntime.run(app, failure = { result.error("smart_sync_unavailable", null, null) }) { store ->
                // MethodChannel.Result is safe on the worker thread. No notification
                // text or exception details should cross the error channel.
                val response: Any? = when (call.method) {
                    "status" -> status(store)
                    "apps" -> SmartSyncRuntime.apps(app)
                    "configure" -> configure(call, store)
                    "readVault" -> store.readVault()
                    "writeVault" -> {
                        store.writeVault(requireNotNull(call.argument<String>("json")))
                        true
                    }
                    "drain" -> {
                        val config = store.settings
                        if (config.enabled && SmartSyncRuntime.granted(app)) {
                            val trusted = config.pins.filter { (pkg, signature) ->
                                signature == SmartSyncIdentity.signer(app, pkg)
                            }.keys
                            store.drain(trusted)
                        } else emptyList<Any>()
                    }
                    "ack" -> {
                        store.ack(requireNotNull(call.argument<List<String>>("ids")))
                        true
                    }
                    "clear" -> {
                        store.clear()
                        SmartSyncAlerts.clear(app)
                        SmartSyncRuntime.unavailable.set(false)
                        true
                    }
                    "notifyPosted" -> {
                        val config = store.settings
                        config.enabled && config.notifyPosted && SmartSyncRuntime.granted(app) &&
                            SmartSyncAlerts.send(app, config, call.argument<String>("body").orEmpty())
                    }
                    else -> {
                        result.notImplemented()
                        return@run
                    }
                }
                result.success(response)
            }
        }
    }

    private fun status(store: SmartSyncStore): Map<String, Any?> {
        val authorized = SmartSyncRuntime.granted(app)
        return store.settings.publicFields() + store.counters() + mapOf(
            "granted" to authorized,
            "connected" to (authorized && SmartSyncRuntime.connected),
            "canNotify" to SmartSyncAlerts.canNotify(app),
            "unavailable" to SmartSyncRuntime.unavailable.getAndSet(false),
            "untrusted" to store.settings.pins.filter { (name, pin) ->
                SmartSyncIdentity.signer(app, name) != pin
            }.keys.toList()
        )
    }

    private fun configure(call: MethodCall, store: SmartSyncStore): Map<String, Any?> {
        val old = store.settings
        val packages = call.argument<List<String>>("packages")?.toSet() ?: old.pins.keys
        require(packages.size <= 128)
        val visible by lazy { SmartSyncRuntime.apps(app).map { it.getValue("package") }.toSet() }
        val pins = packages.associateWith { name ->
            old.pins[name] ?: run {
                require(name in visible)
                requireNotNull(SmartSyncIdentity.signer(app, name))
            }
        }
        val config = SmartSyncSettings(
            enabled = call.argument<Boolean>("enabled") ?: old.enabled,
            pins = pins,
            retentionDays = (call.argument<Int>("retentionDays") ?: old.retentionDays).coerceIn(1, 365),
            notifyDetected = call.argument<Boolean>("notifyDetected") ?: old.notifyDetected,
            notifyPosted = call.argument<Boolean>("notifyPosted") ?: old.notifyPosted,
            hideAmounts = call.argument<Boolean>("hideAmounts") ?: old.hideAmounts
        )
        store.configure(config)
        SmartSyncRuntime.sources(config)
        if (config.enabled) SmartSyncRuntime.rebind(app)
        if (!config.enabled || config.hideAmounts || !config.notifyPosted || !config.notifyDetected) {
            SmartSyncAlerts.clear(app)
        }
        return status(store)
    }
}

/** No raw notification data is ever forwarded. Only an optional structured
 * display string supplied after a committed transaction can be shown. */
internal object SmartSyncAlerts {
    private const val channelId = "centavento.smart.sync"
    private const val alertId = 11417

    fun canNotify(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = context.getSystemService(NotificationManager::class.java).getNotificationChannel(channelId)
            if (channel?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        return true
    }

    fun clear(context: Context) = context.getSystemService(NotificationManager::class.java)
        .cancel(channelId, alertId)

    fun send(context: Context, config: SmartSyncSettings, posted: String?): Boolean {
        if (!config.enabled || (if (posted == null) !config.notifyDetected else !config.notifyPosted)) {
            return false
        }
        return runCatching {
            if (!canNotify(context)) return false
            val manager = context.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(
                    NotificationChannel(channelId, "Centavento Smart Sync", NotificationManager.IMPORTANCE_LOW)
                        .apply { lockscreenVisibility = Notification.VISIBILITY_PRIVATE }
                )
            }
            val open = PendingIntent.getActivity(
                context, alertId, Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            fun builder() = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.drawable.notification_icon_android2)
                .setContentTitle("Centavento Smart Sync")
                .setContentIntent(open)
                .setOnlyAlertOnce(true)
                .setAutoCancel(true)
                .setSilent(true)
                .setLocalOnly(true)
            val message = when {
                posted == null -> "Movimentação detectada. Abra o Centavento para conferir."
                config.hideAmounts || posted.isBlank() -> "Lançamento registrado automaticamente."
                else -> posted.take(200)
            }
            val visible = builder().setContentText("Confira a atualização no aplicativo.").build()
            val alert = builder().setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(visible).setContentText(message).build()
            manager.notify(channelId, alertId, alert)
            true
        }.getOrDefault(false)
    }
}
