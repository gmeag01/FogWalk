package kr.fogexplorer.app.nativebridge;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import java.util.HashMap;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * S10 권한 온보딩(G7)용 플랫폼 채널 핸들러 (`fog/permissions`).
 *
 * 설계 3장·2-1 제약:
 * - 필요한 시점에 권한을 하나씩 요청한다 (정밀 위치, 신체 활동, 알림, 카메라).
 * - 백그라운드 위치 권한(ACCESS_BACKGROUND_LOCATION)은 절대 요청하지 않는다.
 * - 삼성 절전 예외 안내를 위해 배터리 최적화 제외 여부와 제조사 정보를 제공한다.
 */
public final class FogPermissionChannelHandler implements MethodChannel.MethodCallHandler {

    public static final String PERMISSION_METHOD_CHANNEL = "fog/permissions";
    public static final int PERMISSION_REQUEST_CODE = 4701;

    private final Activity activity;
    private final Context appContext;
    private final MethodChannel methodChannel;

    @Nullable
    private MethodChannel.Result pendingResult;
    @Nullable
    private String pendingPermissionKey;

    public FogPermissionChannelHandler(
            @NonNull Activity activity,
            @NonNull BinaryMessenger messenger
    ) {
        this.activity = activity;
        this.appContext = activity.getApplicationContext();
        this.methodChannel = new MethodChannel(messenger, PERMISSION_METHOD_CHANNEL);
        this.methodChannel.setMethodCallHandler(this);
    }

    public void dispose() {
        methodChannel.setMethodCallHandler(null);
        pendingResult = null;
        pendingPermissionKey = null;
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "checkPermission": {
                String key = call.argument("permission");
                if (key == null) {
                    result.error("INVALID_ARGS", "permission 인자가 필요합니다.", null);
                    return;
                }
                result.success(checkPermissionState(key));
                break;
            }
            case "checkAllPermissions": {
                Map<String, String> states = new HashMap<>();
                states.put("preciseLocation", checkPermissionState("preciseLocation"));
                states.put("activityRecognition", checkPermissionState("activityRecognition"));
                states.put("notifications", checkPermissionState("notifications"));
                states.put("camera", checkPermissionState("camera"));
                result.success(states);
                break;
            }
            case "requestPermission": {
                String key = call.argument("permission");
                if (key == null) {
                    result.error("INVALID_ARGS", "permission 인자가 필요합니다.", null);
                    return;
                }
                handleRequestPermission(key, result);
                break;
            }
            case "isIgnoringBatteryOptimizations": {
                result.success(isIgnoringBatteryOptimizations());
                break;
            }
            case "getDeviceManufacturer": {
                result.success(Build.MANUFACTURER != null ? Build.MANUFACTURER : "");
                break;
            }
            case "openBatteryOptimizationSettings": {
                openBatteryOptimizationSettings(result);
                break;
            }
            case "openAppSettings": {
                openAppSettings(result);
                break;
            }
            default:
                result.notImplemented();
                break;
        }
    }

    /**
     * Activity.onRequestPermissionsResult에서 위임받아 대기 중인 Flutter 결과를 완료한다.
     */
    public boolean onRequestPermissionsResult(
            int requestCode,
            @NonNull String[] permissions,
            @NonNull int[] grantResults
    ) {
        if (requestCode != PERMISSION_REQUEST_CODE) {
            return false;
        }
        MethodChannel.Result callback = pendingResult;
        String key = pendingPermissionKey;
        pendingResult = null;
        pendingPermissionKey = null;

        if (callback == null || key == null) {
            return true;
        }

        String currentState = checkPermissionState(key);
        if ("denied".equals(currentState)) {
            String androidPermission = resolveAndroidPermission(key);
            if (androidPermission != null
                    && !ActivityCompat.shouldShowRequestPermissionRationale(activity, androidPermission)) {
                callback.success("permanentlyDenied");
                return true;
            }
        }
        callback.success(currentState);
        return true;
    }

    private void handleRequestPermission(
            @NonNull String key,
            @NonNull MethodChannel.Result result
    ) {
        String current = checkPermissionState(key);
        if ("granted".equals(current)) {
            result.success("granted");
            return;
        }

        String androidPermission = resolveAndroidPermission(key);
        if (androidPermission == null) {
            result.success("granted");
            return;
        }

        if (pendingResult != null) {
            result.error("REQUEST_IN_PROGRESS", "이미 다른 권한 요청이 진행 중입니다.", null);
            return;
        }

        pendingResult = result;
        pendingPermissionKey = key;

        if ("preciseLocation".equals(key)) {
            ActivityCompat.requestPermissions(
                    activity,
                    new String[]{
                            Manifest.permission.ACCESS_FINE_LOCATION,
                            Manifest.permission.ACCESS_COARSE_LOCATION
                    },
                    PERMISSION_REQUEST_CODE
            );
        } else {
            ActivityCompat.requestPermissions(
                    activity,
                    new String[]{androidPermission},
                    PERMISSION_REQUEST_CODE
            );
        }
    }

    @NonNull
    private String checkPermissionState(@NonNull String key) {
        switch (key) {
            case "preciseLocation": {
                boolean fine = isGranted(Manifest.permission.ACCESS_FINE_LOCATION);
                if (fine) {
                    return "granted";
                }
                boolean coarse = isGranted(Manifest.permission.ACCESS_COARSE_LOCATION);
                return coarse ? "approximateOnly" : "denied";
            }
            case "activityRecognition": {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    return "granted";
                }
                return isGranted(Manifest.permission.ACTIVITY_RECOGNITION)
                        ? "granted"
                        : "denied";
            }
            case "notifications": {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                    return "granted";
                }
                return isGranted(Manifest.permission.POST_NOTIFICATIONS)
                        ? "granted"
                        : "denied";
            }
            case "camera": {
                return isGranted(Manifest.permission.CAMERA) ? "granted" : "denied";
            }
            default:
                return "denied";
        }
    }

    @Nullable
    private String resolveAndroidPermission(@NonNull String key) {
        switch (key) {
            case "preciseLocation":
                return Manifest.permission.ACCESS_FINE_LOCATION;
            case "activityRecognition":
                return Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
                        ? Manifest.permission.ACTIVITY_RECOGNITION
                        : null;
            case "notifications":
                return Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                        ? Manifest.permission.POST_NOTIFICATIONS
                        : null;
            case "camera":
                return Manifest.permission.CAMERA;
            default:
                return null;
        }
    }

    private boolean isGranted(@NonNull String permission) {
        return ContextCompat.checkSelfPermission(appContext, permission)
                == PackageManager.PERMISSION_GRANTED;
    }

    private boolean isIgnoringBatteryOptimizations() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return true;
        }
        PowerManager pm = (PowerManager) appContext.getSystemService(Context.POWER_SERVICE);
        if (pm == null) {
            return false;
        }
        return pm.isIgnoringBatteryOptimizations(appContext.getPackageName());
    }

    private void openBatteryOptimizationSettings(@NonNull MethodChannel.Result result) {
        Intent intent = new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            appContext.startActivity(intent);
            result.success(true);
        } catch (Exception ignored) {
            openAppSettings(result);
        }
    }

    private void openAppSettings(@NonNull MethodChannel.Result result) {
        Intent intent = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS);
        intent.setData(Uri.fromParts("package", appContext.getPackageName(), null));
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        appContext.startActivity(intent);
        result.success(true);
    }
}
