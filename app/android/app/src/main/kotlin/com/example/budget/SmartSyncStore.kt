package br.com.jonatha.lume

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.security.KeyStore
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

internal data class SmartSyncSettings(
    val enabled: Boolean = false,
    val pins: Map<String, String> = emptyMap(),
    val retentionDays: Int = 30,
    val notifyDetected: Boolean = false,
    val notifyPosted: Boolean = false,
    val hideAmounts: Boolean = true
) {
    fun publicFields() = mapOf(
        "enabled" to enabled,
        "packages" to pins.keys.toList(),
        "retentionDays" to retentionDays,
        "notifyDetected" to notifyDetected,
        "notifyPosted" to notifyPosted,
        "hideAmounts" to hideAmounts
    )

    fun encode(): ByteArray = JSONObject(publicFields() - "packages")
        .put("pins", JSONObject(pins)).toString().toByteArray()

    companion object {
        fun decode(bytes: ByteArray): SmartSyncSettings {
            val data = JSONObject(String(bytes, Charsets.UTF_8))
            val pins = data.getJSONObject("pins")
            return SmartSyncSettings(
                data.getBoolean("enabled"),
                pins.keys().asSequence().associateWith { pins.getString(it) },
                data.getInt("retentionDays").coerceIn(1, 365),
                data.getBoolean("notifyDetected"),
                data.getBoolean("notifyPosted"),
                data.getBoolean("hideAmounts")
            )
        }
    }
}

/** Local only. Owned by one serial worker, separate from the synced ledger. */
internal class SmartSyncStore(context: Context) : SQLiteOpenHelper(
    context, File(context.noBackupFilesDir, "smart-events.db").absolutePath, null, 1
) {
    private val vault = AtomicFile(File(context.noBackupFilesDir, "smart-vault.bin"))
    private val cipher by lazy {
        val alias = "centavento.smart.v1"
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key = store.getKey(alias, null) as? SecretKey ?: run {
            val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            generator.init(
                KeyGenParameterSpec.Builder(
                    alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                ).setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build()
            )
            generator.generateKey()
        }
        SmartSyncCipher(key)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE events(id TEXT PRIMARY KEY, source TEXT NOT NULL, at INTEGER NOT NULL, payload BLOB)")
        db.execSQL("CREATE INDEX event_age ON events(at)")
        db.execSQL("CREATE INDEX pending_age ON events(at) WHERE payload IS NOT NULL")
        db.execSQL("CREATE TABLE state(singleton INTEGER PRIMARY KEY, config BLOB, discarded INTEGER NOT NULL DEFAULT 0, duplicates INTEGER NOT NULL DEFAULT 0, lastReceived INTEGER)")
        db.execSQL("INSERT INTO state(singleton) VALUES(1)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) =
        error("Unsupported Smart Sync schema")

    private inline fun <T> atomic(block: SQLiteDatabase.() -> T): T = with(writableDatabase) {
        beginTransaction()
        try {
            val value = block()
            setTransactionSuccessful()
            value
        } finally {
            endTransaction()
        }
    }

    private var cached: SmartSyncSettings? = null
    val settings: SmartSyncSettings
        get() = cached ?: readableDatabase.rawQuery("SELECT config FROM state", null).use {
            check(it.moveToFirst())
            if (it.isNull(0)) SmartSyncSettings()
            else SmartSyncSettings.decode(cipher.open("settings", it.getBlob(0)))
        }.also { cached = it }

    fun configure(next: SmartSyncSettings) {
        val removed = settings.pins.keys - next.pins.keys
        val bytes = cipher.seal("settings", next.encode())
        atomic {
            for (source in removed) {
                delete("events", "source = ?", arrayOf(SmartSyncPolicy.hash(source)))
            }
            execSQL("UPDATE state SET config = ?", arrayOf(bytes))
            prune(next.retentionDays)
        }
        cached = next
    }

    private fun SQLiteDatabase.prune(days: Int) {
        val now = System.currentTimeMillis()
        val expired = delete(
            "events", "payload IS NOT NULL AND at < ?",
            arrayOf((now - minOf(7, days) * SmartSyncPolicy.day).toString())
        )
        if (expired > 0) execSQL("UPDATE state SET discarded = discarded + ?", arrayOf(expired))
        delete("events", "at < ?", arrayOf((now - days * SmartSyncPolicy.day).toString()))
        execSQL(
            "DELETE FROM events WHERE rowid IN (SELECT rowid FROM events WHERE payload IS NULL " +
                "ORDER BY at DESC, rowid DESC LIMIT -1 OFFSET " + SmartSyncPolicy.maxHistory + ")"
        )
    }

    private fun SQLiteDatabase.countPending() = rawQuery(
        "SELECT COUNT(*) FROM events WHERE payload IS NOT NULL", null
    ).use { it.moveToFirst(); it.getInt(0) }

    fun counters(): Map<String, Any?> = atomic {
        prune(settings.retentionDays)
        val count = countPending()
        rawQuery("SELECT discarded, duplicates, lastReceived FROM state", null).use {
            check(it.moveToFirst())
            mapOf(
                "pending" to count, "discarded" to it.getLong(0), "duplicates" to it.getLong(1),
                "lastReceivedAt" to if (it.isNull(2)) null else it.getLong(2)
            )
        }
    }

    fun discard() = writableDatabase.execSQL("UPDATE state SET discarded = discarded + 1")

    fun enqueue(source: String, key: String, postedAt: Long, title: String, text: String): Boolean = atomic {
        prune(settings.retentionDays)
        val id = SmartSyncPolicy.eventId(key, postedAt, "$title $text")
        if (rawQuery("SELECT 1 FROM events WHERE id = ?", arrayOf(id)).use { it.moveToFirst() }) {
            execSQL("UPDATE state SET duplicates = duplicates + 1")
            return@atomic false
        }
        if (countPending() >= SmartSyncPolicy.maxPending) {
            // Preserve unacknowledged records and surface the overflow in diagnostics.
            discard()
            return@atomic false
        }
        val event = JSONObject().put("key", key).put("postedAt", postedAt).put("package", source)
            .put("title", title).put("text", text)
        val encrypted = cipher.seal(id, event.toString().toByteArray())
        execSQL(
            "INSERT INTO events(id,source,at,payload) VALUES(?,?,?,?)",
            arrayOf(id, SmartSyncPolicy.hash(source), System.currentTimeMillis(), encrypted)
        )
        execSQL("UPDATE state SET lastReceived = ?", arrayOf(postedAt))
        true
    }

    /** A read never acknowledges a record. Flutter commits before calling ack. */
    fun drain(trusted: Set<String>): List<Map<String, Any>> = atomic {
        prune(settings.retentionDays)
        val events = mutableListOf<Map<String, Any>>()
        val invalid = mutableListOf<String>()
        rawQuery(
            "SELECT id,payload FROM events WHERE payload IS NOT NULL " +
                "ORDER BY at,rowid LIMIT " + SmartSyncPolicy.batchSize, null
        ).use { rows ->
            while (rows.moveToNext()) {
                val id = rows.getString(0)
                val event = JSONObject(String(cipher.open(id, rows.getBlob(1)), Charsets.UTF_8))
                if (event.getString("package") !in trusted) {
                    invalid.add(id)
                    continue
                }
                events.add(
                    mapOf(
                        "id" to id, "key" to event.getString("key"),
                        "package" to event.getString("package"),
                        "postedAt" to event.getLong("postedAt"),
                        "title" to event.getString("title"), "text" to event.getString("text")
                    )
                )
            }
        }
        for (id in invalid) {
            delete("events", "id = ?", arrayOf(id))
            discard()
        }
        events
    }

    fun ack(ids: List<String>) = atomic {
        require(ids.size <= SmartSyncPolicy.batchSize)
        for (id in ids) {
            // A tombstone prevents replays but contains no notification content.
            execSQL("UPDATE events SET payload = NULL WHERE id = ?", arrayOf(id))
        }
    }

    fun clear() = atomic {
        delete("events", null, null)
        execSQL("UPDATE state SET discarded = 0, duplicates = 0, lastReceived = NULL")
    }

    fun readVault(): String? {
        val bytes = try {
            vault.readFully()
        } catch (_: FileNotFoundException) {
            return null
        }
        return String(cipher.open("vault", bytes), Charsets.UTF_8)
    }

    fun writeVault(json: String) {
        val bytes = json.toByteArray()
        require(bytes.size <= 4 * 1024 * 1024)
        val sealed = cipher.seal("vault", bytes)
        val stream = vault.startWrite()
        try {
            stream.write(sealed)
            vault.finishWrite(stream)
        } catch (error: Exception) {
            vault.failWrite(stream)
            throw error
        }
        // Some Android versions only log an AtomicFile rename failure.
        // Never let Flutter acknowledge the batch until the new file is durable.
        check(sealed.contentEquals(vault.readFully()))
    }
}
