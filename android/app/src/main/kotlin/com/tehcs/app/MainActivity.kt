package com.tehcs.app

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth (face / fingerprint) needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Tells the app whether it was built with a Google Maps key. Without
        // one Google's map stays grey, so the app shows its other map.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tehcs/maps")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasKey") result.success(hasMapsKey()) else result.notImplemented()
            }
    }

    private fun hasMapsKey(): Boolean =
        !packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            .metaData?.getString("com.google.android.geo.API_KEY").isNullOrBlank()
}
