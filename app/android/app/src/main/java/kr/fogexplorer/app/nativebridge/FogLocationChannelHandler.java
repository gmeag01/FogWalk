package kr.fogexplorer.app.nativebridge;

import android.Manifest;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.provider.Settings;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.content.ContextCompat;

import com.google.android.gms.location.CurrentLocationRequest;
import com.google.android.gms.location.FusedLocationProviderClient;
import com.google.android.gms.location.LocationServices;
import com.google.android.gms.location.Priority;
import com.google.android.gms.tasks.CancellationTokenSource;

import java.util.HashMap;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * 로드맵 5-3 플랫폼 채널 구현:
 * - EventChannel "fog/trace": JSONL 한 줄씩 송신
 * - MethodChannel "fog/location": startTracking, stopTracking, getCurrentLocation(timeoutMs)
 *
 * MethodChannel "fog/notification"은 탐험 중 알림에 쓴다. Flutter가 update, clear를 부르고
 * 알림 버튼을 누르면 pause, resume, stop을 Flutter로 보낸다.
 */
public final class FogLocationChannelHandler
        implements MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    public static final String TRACE_EVENT_CHANNEL = "fog/trace";
    public static final String LOCATION_METHOD_CHANNEL = "fog/location";
    public static final String NOTIFICATION_METHOD_CHANNEL = "fog/notification";

    private static final long DEFAULT_CURRENT_LOCATION_TIMEOUT_MS = 15_000L;

    private final Context appContext;
    private final MethodChannel methodChannel;
    private final EventChannel eventChannel;
    private final MethodChannel notificationChannel;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private final FusedLocationProviderClient fusedLocationClient;

    @Nullable
    private volatile EventChannel.EventSink eventSink;

    public FogLocationChannelHandler(
            @NonNull Context context,
            @NonNull BinaryMessenger messenger
    ) {
        this.appContext = context.getApplicationContext();
        this.fusedLocationClient = LocationServices.getFusedLocationProviderClient(appContext);

        this.methodChannel = new MethodChannel(messenger, LOCATION_METHOD_CHANNEL);
        this.methodChannel.setMethodCallHandler(this);

        this.eventChannel = new EventChannel(messenger, TRACE_EVENT_CHANNEL);
        this.eventChannel.setStreamHandler(this);

        this.notificationChannel = new MethodChannel(messenger, NOTIFICATION_METHOD_CHANNEL);
        this.notificationChannel.setMethodCallHandler(this::onNotificationMethodCall);

        LocationForegroundService.setTraceListener(this::emitTraceLineOnMainThread);
        LocationForegroundService.setActionListener(
                action -> notificationChannel.invokeMethod(action, null)
        );
    }

    public void dispose() {
        LocationForegroundService.setTraceListener(null);
        LocationForegroundService.setActionListener(null);
        notificationChannel.setMethodCallHandler(null);
        methodChannel.setMethodCallHandler(null);
        eventChannel.setStreamHandler(null);
        eventSink = null;
    }

    @Override
    public void onListen(@Nullable Object arguments, @NonNull EventChannel.EventSink events) {
        this.eventSink = events;
    }

    @Override
    public void onCancel(@Nullable Object arguments) {
        this.eventSink = null;
    }

    private void emitTraceLineOnMainThread(@NonNull String jsonLine) {
        mainHandler.post(() -> {
            EventChannel.EventSink sink = eventSink;
            if (sink != null) {
                sink.success(jsonLine);
            }
        });
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "startTracking":
                handleStartTracking(result);
                break;
            case "stopTracking":
                handleStopTracking(result);
                break;
            case "isTracking":
                result.success(LocationForegroundService.isRunning());
                break;
            case "getCurrentLocation":
                Number timeoutArg = call.argument("timeoutMs");
                long timeoutMs = timeoutArg != null
                        ? Math.max(1000L, timeoutArg.longValue())
                        : DEFAULT_CURRENT_LOCATION_TIMEOUT_MS;
                handleGetCurrentLocation(timeoutMs, result);
                break;
            case "openBatteryOptimizationSettings":
                handleOpenBatterySettings(result);
                break;
            default:
                result.notImplemented();
                break;
        }
    }

    private void onNotificationMethodCall(
            @NonNull MethodCall call,
            @NonNull MethodChannel.Result result
    ) {
        switch (call.method) {
            case "update":
                try {
                    LocationForegroundService.updateNotice(
                            appContext,
                            call.argument("title"),
                            call.argument("text"),
                            Boolean.TRUE.equals(call.argument("paused")),
                            Boolean.TRUE.equals(call.argument("demo"))
                    );
                    result.success(null);
                } catch (IllegalStateException e) {
                    // 앱이 화면에 없을 때는 서비스를 새로 띄울 수 없다(Android 12+)
                    result.error("SERVICE_START_DENIED", e.getMessage(), null);
                }
                break;
            case "clear":
                handleStopTracking(result);
                break;
            case "vehiclePrompt":
                LocationForegroundService.showVehicleStopPrompt(appContext);
                result.success(null);
                break;
            default:
                result.notImplemented();
                break;
        }
    }

    private void handleStartTracking(@NonNull MethodChannel.Result result) {
        if (!hasFineLocationPermission()) {
            result.error(
                    "PERMISSION_DENIED",
                    "정밀 위치 권한(ACCESS_FINE_LOCATION)이 필요합니다.",
                    null
            );
            return;
        }

        Intent serviceIntent = new Intent(appContext, LocationForegroundService.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            appContext.startForegroundService(serviceIntent);
        } else {
            appContext.startService(serviceIntent);
        }
        result.success(true);
    }

    private void handleStopTracking(@NonNull MethodChannel.Result result) {
        Intent serviceIntent = new Intent(appContext, LocationForegroundService.class);
        appContext.stopService(serviceIntent);
        result.success(true);
    }

    private void handleGetCurrentLocation(long timeoutMs, @NonNull MethodChannel.Result result) {
        if (!hasFineLocationPermission()) {
            result.error(
                    "PERMISSION_DENIED",
                    "정밀 위치 권한(ACCESS_FINE_LOCATION)이 필요합니다.",
                    null
            );
            return;
        }

        CancellationTokenSource cts = new CancellationTokenSource();
        final boolean[] completed = new boolean[]{false};

        Runnable timeoutTask = () -> {
            if (!completed[0]) {
                completed[0] = true;
                cts.cancel();
                result.error(
                        "TIMEOUT",
                        "현재 위치 측정 시간이 초과되었습니다(" + timeoutMs + "ms).",
                        null
                );
            }
        };
        mainHandler.postDelayed(timeoutTask, timeoutMs);

        CurrentLocationRequest request = new CurrentLocationRequest.Builder()
                .setPriority(Priority.PRIORITY_HIGH_ACCURACY)
                .setDurationMillis(timeoutMs)
                .setMaxUpdateAgeMillis(10_000L)
                .build();

        try {
            fusedLocationClient.getCurrentLocation(request, cts.getToken())
                    .addOnSuccessListener(location -> {
                        if (completed[0]) {
                            return;
                        }
                        completed[0] = true;
                        mainHandler.removeCallbacks(timeoutTask);

                        if (location == null) {
                            result.error("NO_LOCATION", "현재 위치를 가져올 수 없습니다.", null);
                            return;
                        }
                        if (LocationForegroundService.isLocationMock(location)) {
                            result.error("MOCK_LOCATION", "모의 위치는 허용되지 않습니다.", null);
                            return;
                        }

                        long elapsedMs = location.getElapsedRealtimeNanos() > 0L
                                ? location.getElapsedRealtimeNanos() / 1_000_000L
                                : SystemClock.elapsedRealtime();

                        Map<String, Object> payload = new HashMap<>();
                        payload.put("lat", location.getLatitude());
                        payload.put("lng", location.getLongitude());
                        payload.put("accuracyM", location.hasAccuracy() ? (double) location.getAccuracy() : 999.0);
                        payload.put("fixedAtMs", System.currentTimeMillis());
                        payload.put("elapsedMs", elapsedMs);
                        payload.put("isMock", false);
                        result.success(payload);
                    })
                    .addOnFailureListener(error -> {
                        if (completed[0]) {
                            return;
                        }
                        completed[0] = true;
                        mainHandler.removeCallbacks(timeoutTask);
                        result.error("LOCATION_ERROR", error.getMessage(), null);
                    });
        } catch (SecurityException e) {
            completed[0] = true;
            mainHandler.removeCallbacks(timeoutTask);
            result.error("PERMISSION_DENIED", e.getMessage(), null);
        }
    }

    private void handleOpenBatterySettings(@NonNull MethodChannel.Result result) {
        Intent intent = new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            appContext.startActivity(intent);
            result.success(true);
        } catch (Exception ignored) {
            Intent fallback = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS);
            fallback.setData(Uri.fromParts("package", appContext.getPackageName(), null));
            fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            appContext.startActivity(fallback);
            result.success(true);
        }
    }

    private boolean hasFineLocationPermission() {
        return ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED;
    }
}
