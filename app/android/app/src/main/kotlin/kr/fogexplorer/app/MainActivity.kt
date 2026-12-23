package kr.fogexplorer.app

import android.content.Context
import android.content.pm.PackageManager
import kr.fogexplorer.app.nativebridge.FogLocationChannelHandler
import kr.fogexplorer.app.nativebridge.FogPermissionChannelHandler
import kr.fogexplorer.app.nativebridge.LocationForegroundService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionChannelHandler: FogPermissionChannelHandler? = null
    private var configChannel: MethodChannel? = null

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        engineOwner = this
        return liveEngine
    }

    /** 탐험 중에는 화면이 닫혀도(최근 앱에서 밀어 없애기 등) 엔진을 남겨 기록을 잇는다. */
    override fun shouldDestroyEngineWithHost(): Boolean =
        engineOwner === this && !LocationForegroundService.isRunning()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (liveEngine !== flutterEngine) {
            liveEngine = flutterEngine
            locationChannelHandler = FogLocationChannelHandler(
                applicationContext,
                flutterEngine.dartExecutor.binaryMessenger
            )
        }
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
        if (shouldDestroyEngineWithHost()) {
            locationChannelHandler?.dispose()
            locationChannelHandler = null
            liveEngine = null
        }
        permissionChannelHandler?.dispose()
        permissionChannelHandler = null
        configChannel?.setMethodCallHandler(null)
        configChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        super.onDestroy()
        if (engineOwner === this) engineOwner = null
    }

    private companion object {
        // 화면이 아니라 프로세스에 묶인다. 화면을 다시 열면 살아 있는 엔진에 붙는다
        var liveEngine: FlutterEngine? = null
        var locationChannelHandler: FogLocationChannelHandler? = null
        var engineOwner: MainActivity? = null
    }
}
