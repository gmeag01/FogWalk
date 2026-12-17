package kr.fogexplorer.fog_poc

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fog_poc/config")
            .setMethodCallHandler { call, result ->
                if (call.method == "getNaverMapClientId") {
                    val appInfo = packageManager.getApplicationInfo(
                        packageName,
                        PackageManager.GET_META_DATA,
                    )
                    val clientId = appInfo.metaData?.getString("com.naver.maps.map.CLIENT_ID") ?: ""
                    result.success(clientId)
                } else {
                    result.notImplemented()
                }
            }
    }
}
