package br.com.jonatha.lume

import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

private const val MAX_BACKUP_BYTES = 512L * 1024 * 1024

class MainActivity : FlutterFragmentActivity() {
    private data class BackupExport(
        val source: File,
        val size: Long,
        val result: MethodChannel.Result
    )

    private var pendingBackup: BackupExport? = null
    private var smartSync: SmartSyncBridge? = null
    private var playBridge: PlayBridge? = null
    private var emojiBridge: EmojiBridge? = null
    private var widgetBridge: WidgetBridge? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        widgetBridge?.accept(intent)
    }
    private val requestAlerts = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { allowed -> smartSync?.permissionResult(allowed) }
    private var tourChannel: MethodChannel? = null
    private var brandChannel: MethodChannel? = null
    private var pendingLauncherColor: String? = null

    override fun onStop() {
        super.onStop()
        if (isChangingConfigurations) return
        // Disabling the launcher of a visible task can send it to the home
        // screen even with DONT_KILL_APP. Apply only the final selection.
        val color = pendingLauncherColor ?: return
        try {
            chooseLauncherIcon(color)
            pendingLauncherColor = null
        } catch (e: RuntimeException) {
            android.util.Log.w("Centavento", "Ícone indisponível", e)
        }
    }
    private var backupChannel: MethodChannel? = null
    private val chooseBackupDestination = registerForActivityResult(
        ActivityResultContracts.CreateDocument("application/vnd.sqlite3")
    ) { destination ->
        val export = pendingBackup ?: return@registerForActivityResult
        if (destination == null) {
            pendingBackup = null
            export.result.success(false)
        } else {
            writeBackup(export, destination)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Upgrades retain the retired widgets' private balance snapshot.
        // This file belonged exclusively to the removed Android plugin.
        val legacySnapshot = getSharedPreferences("HomeWidgetPreferences", MODE_PRIVATE)
        if (legacySnapshot.all.isNotEmpty()) legacySnapshot.edit().clear().apply()
        AccountSession(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        playBridge = PlayBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        emojiBridge = EmojiBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        widgetBridge = WidgetBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        widgetBridge?.accept(intent)

        // A completion flag belongs to this installation, never to a ledger,
        // a Google account or an Android device-transfer backup.
        tourChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "centavento/tour").also {
            it.setMethodCallHandler { call, result ->
                val marker = File(noBackupFilesDir, "tour-complete")
                try {
                    when (call.method) {
                        "completed" -> result.success(marker.isFile)
                        "finish" -> result.success(marker.isFile || marker.createNewFile())
                        else -> result.notImplemented()
                    }
                } catch (_: IOException) {
                    result.error("storage", null, null)
                }
            }
        }
        brandChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "centavento/brand").also {
            it.setMethodCallHandler { call, result ->
                val variant = call.arguments as? String
                if (call.method != "setIcon" || variant == null) {
                    result.notImplemented()
                } else {
                    pendingLauncherColor = variant
                    result.success(null)
                }
            }
        }
        smartSync = SmartSyncBridge(this, flutterEngine.dartExecutor.binaryMessenger) {
            requestAlerts.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        }
        backupChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "centavento/backup_export"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method != "saveBackup") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingBackup != null) {
                    result.error("busy", null, null)
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("sourcePath")
                val name = call.argument<String>("fileName")
                val size = call.argument<Number>("size")?.toLong()
                val source = path?.let { backupFile(it, name) }
                if (source == null || size == null || size !in 100L..MAX_BACKUP_BYTES) {
                    result.error("source", null, null)
                    return@setMethodCallHandler
                }
                pendingBackup = BackupExport(source, size, result)
                try {
                    chooseBackupDestination.launch(source.name)
                } catch (_: RuntimeException) {
                    pendingBackup = null
                    result.error("unavailable", null, null)
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        emojiBridge?.detach()
        emojiBridge = null
        playBridge?.detach()
        playBridge = null
        widgetBridge?.detach()
        widgetBridge = null
        tourChannel?.setMethodCallHandler(null)
        tourChannel = null
        brandChannel?.setMethodCallHandler(null)
        brandChannel = null
        smartSync?.detach()
        smartSync = null
        backupChannel?.setMethodCallHandler(null)
        backupChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun backupFile(path: String, name: String?): File? {
        return runCatching {
            val folder = File(filesDir, "lume/backups").canonicalFile
            File(path).canonicalFile.takeIf {
                it.parentFile == folder && it.name == name && it.isFile
            }
        }.getOrNull()
    }

    private fun writeBackup(export: BackupExport, destination: Uri) {
        thread(name = "centavento-backup-export") {
            val saved = try {
                export.source.inputStream().use { input ->
                    val stream = contentResolver.openOutputStream(destination, "w")
                        ?: throw IOException("Unable to open backup destination")
                    stream.use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var remaining = export.size
                        while (remaining > 0L) {
                            val chunkSize = minOf(remaining, buffer.size.toLong()).toInt()
                            val read = input.read(buffer, 0, chunkSize)
                            if (read == -1) throw IOException("Backup source changed")
                            output.write(buffer, 0, read)
                            remaining -= read
                        }
                        if (input.read() != -1) throw IOException("Backup source changed")
                    }
                }
                true
            } catch (_: Exception) {
                runCatching { DocumentsContract.deleteDocument(contentResolver, destination) }
                false
            }
            runOnUiThread {
                pendingBackup = null
                if (saved) {
                    export.result.success(true)
                } else {
                    export.result.error("write", null, null)
                }
            }
        }
    }
}
