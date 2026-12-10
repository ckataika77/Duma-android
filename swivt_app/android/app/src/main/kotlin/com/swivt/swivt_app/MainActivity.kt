package com.swivt.swivt_app

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Hands Dart the Maps key from the manifest, for address lookups.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "swivt/config")
            .setMethodCallHandler { call, result ->
                if (call.method == "mapsApiKey") {
                    val info = packageManager.getApplicationInfo(
                        packageName,
                        PackageManager.GET_META_DATA,
                    )
                    result.success(info.metaData?.getString("com.google.android.geo.API_KEY"))
                } else {
                    result.notImplemented()
                }
            }
    }
}
