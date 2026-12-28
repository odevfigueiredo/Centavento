package br.com.jonatha.lume

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Telephony

internal object SmartSyncIdentity {
    /** Pin the signing identity at explicit enrollment, never silently replace a pin. */
    @Suppress("DEPRECATION")
    fun signer(context: Context, name: String): String? {
        if (name == context.packageName || name == Telephony.Sms.getDefaultSmsPackage(context)) return null
        val pm = context.packageManager
        return try {
            val signers = if (Build.VERSION.SDK_INT >= 28) {
                pm.getPackageInfo(name, PackageManager.GET_SIGNING_CERTIFICATES)
                    .signingInfo?.apkContentsSigners
            } else {
                pm.getPackageInfo(name, PackageManager.GET_SIGNATURES).signatures
            }
            signers?.takeIf { it.isNotEmpty() }?.map { SmartSyncPolicy.digest(it.toByteArray()) }
                ?.sorted()?.joinToString(":")
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }
}
