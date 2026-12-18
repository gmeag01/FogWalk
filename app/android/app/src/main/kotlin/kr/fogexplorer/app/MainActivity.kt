package kr.fogexplorer.app

import android.content.pm.PackageManager
import kr.fogexplorer.app.nativebridge.FogLocationChannelHandler
import kr.fogexplorer.app.nativebridge.FogPermissionChannelHandler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var locationChannelHandler: FogLocationChannelHandler? = null
    private var permissionChannelHandler: FogPermissionChannelHandler? = null
    private var configChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        locationChannelHandler = FogLocationChannelHandler(
            this,
            flutterEngine.dartExecutor.binaryMessenger
        )
        permissionChannelHandler = FogPermissionChannelHandler(
            this,
            flutterEngine.dartExecutor.binaryMessenger
        )
        configChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "fog/config"
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "getNaverMapClientId") {
                    val appInfo = packageManager.getApplicationInfo(
                        packageName,
                        PackageManager.GET_META_DATA,
                    )
                    val clientId =
                        appInfo.metaData?.getString("com.naver.maps.map.CLIENT_ID") ?: ""
                    result.success(clientId)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        val handled = permissionChannelHandler?.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults
        ) ?: false
        if (!handled) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        locationChannelHandler?.dispose()
        locationChannelHandler = null
        permissionChannelHandler?.dispose()
        permissionChannelHandler = null
        configChannel?.setMethodCallHandler(null)
        configChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
