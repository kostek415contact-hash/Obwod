package pl.obwod.obwod

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FragmentActivity wymaga tego okno odcisku palca
class MainActivity : FlutterFragmentActivity() {
    // „Zapisz w telefonie”: czekamy, aż użytkownik wybierze miejsce
    private var saving: Pair<String, MethodChannel.Result>? = null
    private val saveCode = 41

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != saveCode) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (path, result) = saving ?: return
        saving = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(uri, "wt")!!.use { out ->
                File(path).inputStream().use { it.copyTo(out) }
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("save", e.message, null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obwod/przypomnienia")
            .setMethodCallHandler { call, result ->
                if (call.method == "save") {
                    saving?.second?.success(false)
                    saving = call.argument<String>("path")!! to result
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(call.argument<String>("mime"))
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    startActivityForResult(intent, saveCode)
                    return@setMethodCallHandler
                }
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
