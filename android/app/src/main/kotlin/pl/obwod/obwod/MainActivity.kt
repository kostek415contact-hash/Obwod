package pl.obwod.obwod

import android.Manifest
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity wymaga tego okno odcisku palca
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obwod/przypomnienia")
            .setMethodCallHandler { call, result ->
                if (call.method == "device") {
                    result.success("${Build.MANUFACTURER} ${Build.MODEL}".take(80))
                    return@setMethodCallHandler
                }
                if (call.method == "metered") {
                    val network = getSystemService(ConnectivityManager::class.java)
                    result.success(network?.isActiveNetworkMetered ?: false)
                    return@setMethodCallHandler
                }
                if (call.method != "schedule") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val items = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                Reminders.replace(this, items)
                if (call.argument<Boolean>("ask") == true && Build.VERSION.SDK_INT >= 33 &&
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                    PackageManager.PERMISSION_GRANTED
                ) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                }
                result.success(null)
            }
    }
}
