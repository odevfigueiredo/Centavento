package br.com.jonatha.lume

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal class AccountSession(context: Context,messenger: BinaryMessenger) {
    private val file=File(context.noBackupFilesDir,"centavento.account")
    private fun key(): SecretKey {
        val alias="centavento.account.v1"
        val store=KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        return store.getKey(alias,null) as? SecretKey ?: KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    init {
        MethodChannel(messenger,"centavento/session").setMethodCallHandler { call, reply ->
            try {
                when(call.method) {
                    "read" -> {
                        if(!file.exists()) reply.success(null) else {
                            val data=file.readBytes()
                            val cipher=Cipher.getInstance("AES/GCM/NoPadding")
                            cipher.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,data,0,12))
                            reply.success(String(cipher.doFinal(data,12,data.size-12),Charsets.UTF_8))
                        }
                    }
                    "write" -> {
                        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
                        cipher.init(Cipher.ENCRYPT_MODE,key())
                        check(cipher.iv.size==12)
                        file.writeBytes(cipher.iv+cipher.doFinal((call.arguments as String).toByteArray()))
                        reply.success(true)
                    }
                    "clear" -> reply.success(!file.exists() || file.delete())
                    else -> reply.notImplemented()
                }
            } catch (_:Exception) { reply.error("session",null,null) }
        }
    }
}
