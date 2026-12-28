package br.com.jonatha.lume

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle

// A concrete default launcher is needed by the Flutter tool. Only this entry
// point and its alternate icons change state, never the running Flutter host.
class LauncherEmerald : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val app = Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            app.putExtras(intent)
        }
        startActivity(app)
        finish()
    }
}

private val launcherColors = listOf(
    "Emerald", "Mint", "Cyan", "Blue", "Lavender",
    "Violet", "Coral", "Amber", "Gold", "Silver"
)

fun MainActivity.chooseLauncherIcon(variant: String) {
    require(variant in launcherColors)
    val pm = packageManager
    val flags = PackageManager.DONT_KILL_APP
    // Enable the replacement first on devices without atomic updates.
    val changes = launcherColors.sortedBy { it != variant }.mapNotNull { color ->
        val component = ComponentName(packageName, "br.com.jonatha.lume.Launcher$color")
        val enabled = when (pm.getComponentEnabledSetting(component)) {
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> color == "Emerald"
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            else -> false
        }
        if (enabled == (color == variant)) null
        else component to if (color == variant) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                          else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
    }
    if (changes.isEmpty()) return
    if (Build.VERSION.SDK_INT >= 33) {
        pm.setComponentEnabledSettings(changes.map { (name, state) ->
            PackageManager.ComponentEnabledSetting(name, state, flags)
        })
    } else {
        for ((name, state) in changes) pm.setComponentEnabledSetting(name, state, flags)
    }
}
