package kr.fogexplorer.app

import kr.fogexplorer.app.nativebridge.FogLocationChannelHandler
import kr.fogexplorer.app.nativebridge.FogPermissionChannelHandler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var locationChannelHandler: FogLocationChannelHandler? = null
    private var permissionChannelHandler: FogPermissionChannelHandler? = null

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
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
