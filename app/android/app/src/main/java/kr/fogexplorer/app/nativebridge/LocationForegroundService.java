package kr.fogexplorer.app.nativebridge;

import android.Manifest;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.content.pm.ServiceInfo;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.location.Location;
import android.os.Build;
import android.os.IBinder;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.app.NotificationCompat;
import androidx.core.app.ServiceCompat;
import androidx.core.content.ContextCompat;

import com.google.android.gms.location.ActivityRecognition;
import com.google.android.gms.location.ActivityRecognitionClient;
import com.google.android.gms.location.ActivityRecognitionResult;
import com.google.android.gms.location.DetectedActivity;
import com.google.android.gms.location.FusedLocationProviderClient;
import com.google.android.gms.location.LocationCallback;
import com.google.android.gms.location.LocationRequest;
import com.google.android.gms.location.LocationResult;
import com.google.android.gms.location.LocationServices;
import com.google.android.gms.location.Priority;

import org.json.JSONException;
import org.json.JSONObject;

import java.util.concurrent.atomic.AtomicBoolean;

import kr.fogexplorer.app.MainActivity;

/**
 * 포그라운드 위치·걸음 센서 서비스.
 *
 * 설계 5-4 및 로드맵 5-1 규약에 따라:
 * - PRIORITY_HIGH_ACCURACY, 5초 간격, 최소 2초, 최소 이동 5m
 * - TYPE_STEP_DETECTOR 걸음 이벤트
 * - elapsedRealtimeNanos 기준 밀리초(t)를 JSONL 한 줄로 전달
 *
 * 탐험 중 알림에 Flutter가 보낸 요약을 보여 주고, 알림 버튼은 Flutter로 넘긴다.
 * 데모 탐험은 위치를 쓰지 않으므로 알림만 띄운다.
 */
public final class LocationForegroundService extends Service implements SensorEventListener {
    private static final String TAG = "FogLocationService";
    private static final String CHANNEL_ID = "fog_exploration_tracking";
    private static final int NOTIFICATION_ID = 4101;

    private static final long LOCATION_INTERVAL_MS = 5000L;
    private static final long MIN_LOCATION_INTERVAL_MS = 2000L;
    private static final float MIN_UPDATE_DISTANCE_M = 5.0f;
    private static final long ACTIVITY_DETECTION_INTERVAL_MS = 10000L;
    private static final String ACTION_ACTIVITY_UPDATE =
            "kr.fogexplorer.app.action.ACTIVITY_UPDATE";

    public interface TraceListener {
        void onTraceJsonLine(@NonNull String jsonLine);
    }

    /** 알림 버튼을 눌렀을 때 "pause", "resume", "stop" 중 하나를 받는다. */
    public interface ActionListener {
        void onNotificationAction(@NonNull String action);
    }

    private static final String EXTRA_DEMO = "demo";
    private static final String DEFAULT_TITLE = "탐험 중";

    private static final AtomicBoolean RUNNING = new AtomicBoolean(false);
    @Nullable
    private static volatile TraceListener traceListener;
    @Nullable
    private static volatile ActionListener actionListener;

    // 아래 값은 메인 스레드에서만 읽고 쓴다. 서비스가 뜨기 전에 온 요약도 첫 알림에 쓴다.
    @Nullable
    private static LocationForegroundService instance;
    private static String noticeTitle = DEFAULT_TITLE;
    private static String noticeText = "";
    private static boolean paused;

    private boolean demo;
    private FusedLocationProviderClient fusedLocationClient;
    private LocationCallback locationCallback;
    private SensorManager sensorManager;
    @Nullable
    private Sensor stepDetectorSensor;
    private ActivityRecognitionClient activityRecognitionClient;
    @Nullable
    private PendingIntent activityPendingIntent;
    private final BroadcastReceiver activityReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            if (intent == null || !ActivityRecognitionResult.hasResult(intent)) {
                return;
            }
            ActivityRecognitionResult result = ActivityRecognitionResult.extractResult(intent);
            if (result == null) {
                return;
            }
            String kind = mapActivityKind(result.getMostProbableActivity().getType());
            if (kind != null) {
                emitActivitySample(SystemClock.elapsedRealtime(), kind);
            }
        }
    };

    public static void setTraceListener(@Nullable TraceListener listener) {
        traceListener = listener;
    }

    public static void setActionListener(@Nullable ActionListener listener) {
        actionListener = listener;
    }

    /** 알림 요약을 바꾼다. 데모 탐험이면 서비스가 없을 때 새로 띄운다. */
    public static void updateNotice(
            @NonNull Context context,
            @NonNull String title,
            @NonNull String text,
            boolean isPaused,
            boolean isDemo
    ) {
        boolean pausedChanged = paused != isPaused;
        noticeTitle = title;
        noticeText = text;
        paused = isPaused;
        LocationForegroundService service = instance;
        if (service == null) {
            if (isDemo) {
                ContextCompat.startForegroundService(
                        context,
                        new Intent(context, LocationForegroundService.class).putExtra(EXTRA_DEMO, true)
                );
            }
            return;
        }
        if (pausedChanged && !service.demo) {
            // 서비스는 그대로 두고 센서만 끈다. 서비스를 내리면 화면 밖에서 다시 위치를 켤 수 없다
            if (isPaused) {
                service.stopSensors();
            } else {
                service.startSensors();
            }
        }
        NotificationManager manager = service.getSystemService(NotificationManager.class);
        if (manager != null) {
            manager.notify(NOTIFICATION_ID, service.buildNotification());
        }
    }

    /** 장기 차량 이동(20~30분) 시 탐험 끝내기 유도 알림을 띄운다. */
    public static void showVehicleStopPrompt(@NonNull Context context) {
        Context app = context.getApplicationContext();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                && ContextCompat.checkSelfPermission(app, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) {
            return;
        }
        Intent open = new Intent(app, MainActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent contentIntent = PendingIntent.getActivity(
                app,
                4201,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );
        NotificationCompat.Builder builder = new NotificationCompat.Builder(app, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_menu_compass)
                .setContentTitle("차량 이동이 이어지고 있어요")
                .setContentText("탐험을 깜빡하셨나요? 탐험을 끝내고 기록을 저장할 수 있어요.")
                .setContentIntent(contentIntent)
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT);
        NotificationManager nm =
                (NotificationManager) app.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm != null) {
            nm.notify(NOTIFICATION_ID + 1, builder.build());
        }
    }

    public static boolean isRunning() {
        return RUNNING.get();
    }

    @Override
    public void onCreate() {
        super.onCreate();
        instance = this;
        fusedLocationClient = LocationServices.getFusedLocationProviderClient(this);
        activityRecognitionClient = ActivityRecognition.getClient(this);
        sensorManager = (SensorManager) getSystemService(Context.SENSOR_SERVICE);
        if (sensorManager != null) {
            stepDetectorSensor = sensorManager.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR);
        }
        createNotificationChannel();
        locationCallback = new LocationCallback() {
            @Override
            public void onLocationResult(@NonNull LocationResult locationResult) {
                for (Location location : locationResult.getLocations()) {
                    emitLocationSample(location);
                }
            }
        };
    }

    @Override
    public int onStartCommand(@Nullable Intent intent, int flags, int startId) {
        String action = intent == null ? null : intent.getAction();
        if (action != null) {
            ActionListener listener = actionListener;
            if (RUNNING.get() && listener != null) {
                listener.onNotificationAction(action);
            } else {
                stopSelf();
            }
            return START_NOT_STICKY;
        }

        demo = intent != null && intent.getBooleanExtra(EXTRA_DEMO, false);
        ServiceCompat.startForeground(
                this,
                NOTIFICATION_ID,
                buildNotification(),
                demo
                        ? ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                        : ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
        );

        if (RUNNING.compareAndSet(false, true) && !demo) {
            startSensors();
        }
        // 프로세스가 죽으면 기록할 Flutter 엔진도 없다. 서비스만 되살리지 않는다
        return START_NOT_STICKY;
    }

    private void startSensors() {
        startLocationUpdates();
        startStepSensor();
        startActivityRecognition();
    }

    private void stopSensors() {
        stopLocationUpdates();
        stopStepSensor();
        stopActivityRecognition();
    }

    @Override
    public void onDestroy() {
        RUNNING.set(false);
        instance = null;
        noticeTitle = DEFAULT_TITLE;
        noticeText = "";
        paused = false;
        stopSensors();
        super.onDestroy();
    }

    @Nullable
    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private void startLocationUpdates() {
        boolean hasFine = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED;

        if (!hasFine) {
            Log.w(TAG, "ACCESS_FINE_LOCATION permission not granted; stopping service.");
            stopSelf();
            return;
        }

        LocationRequest request = new LocationRequest.Builder(
                Priority.PRIORITY_HIGH_ACCURACY,
                LOCATION_INTERVAL_MS
        )
                .setMinUpdateIntervalMillis(MIN_LOCATION_INTERVAL_MS)
                .setMinUpdateDistanceMeters(MIN_UPDATE_DISTANCE_M)
                .build();

        try {
            fusedLocationClient.requestLocationUpdates(
                    request,
                    locationCallback,
                    Looper.getMainLooper()
            );
        } catch (SecurityException e) {
            Log.e(TAG, "Failed to request location updates", e);
            stopSelf();
        }
    }

    private void stopLocationUpdates() {
        if (fusedLocationClient != null && locationCallback != null) {
            fusedLocationClient.removeLocationUpdates(locationCallback);
        }
    }

    private void startStepSensor() {
        if (sensorManager == null || stepDetectorSensor == null) {
            Log.w(TAG, "TYPE_STEP_DETECTOR sensor unavailable on this device.");
            return;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            boolean hasActivityRecognition = ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.ACTIVITY_RECOGNITION
            ) == PackageManager.PERMISSION_GRANTED;
            if (!hasActivityRecognition) {
                Log.w(TAG, "ACTIVITY_RECOGNITION permission not granted; step sensor skipped.");
                return;
            }
        }
        sensorManager.registerListener(
                this,
                stepDetectorSensor,
                SensorManager.SENSOR_DELAY_NORMAL
        );
    }

    private void stopStepSensor() {
        if (sensorManager != null) {
            sensorManager.unregisterListener(this);
        }
    }

    private void startActivityRecognition() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            boolean hasActivityRecognition = ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.ACTIVITY_RECOGNITION
            ) == PackageManager.PERMISSION_GRANTED;
            if (!hasActivityRecognition) {
                Log.w(TAG, "ACTIVITY_RECOGNITION permission not granted; activity updates skipped.");
                return;
            }
        }
        IntentFilter filter = new IntentFilter(ACTION_ACTIVITY_UPDATE);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(activityReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(activityReceiver, filter);
        }

        Intent intent = new Intent(ACTION_ACTIVITY_UPDATE);
        intent.setPackage(getPackageName());
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            flags |= PendingIntent.FLAG_MUTABLE;
        }
        activityPendingIntent = PendingIntent.getBroadcast(this, 0, intent, flags);
        try {
            activityRecognitionClient.requestActivityUpdates(
                    ACTIVITY_DETECTION_INTERVAL_MS,
                    activityPendingIntent
            );
        } catch (SecurityException e) {
            Log.e(TAG, "Failed to request activity updates", e);
        }
    }

    private void stopActivityRecognition() {
        if (activityPendingIntent != null) {
            try {
                activityRecognitionClient.removeActivityUpdates(activityPendingIntent);
            } catch (SecurityException e) {
                Log.w(TAG, "Failed to remove activity updates", e);
            }
            activityPendingIntent = null;
        }
        try {
            unregisterReceiver(activityReceiver);
        } catch (IllegalArgumentException ignored) {
            // Receiver was not registered.
        }
    }

    @Nullable
    private static String mapActivityKind(int detectedType) {
        switch (detectedType) {
            case DetectedActivity.WALKING:
                return "WALKING";
            case DetectedActivity.ON_FOOT:
                return "ON_FOOT";
            case DetectedActivity.RUNNING:
                return "RUNNING";
            case DetectedActivity.IN_VEHICLE:
                return "IN_VEHICLE";
            case DetectedActivity.ON_BICYCLE:
                return "ON_BICYCLE";
            case DetectedActivity.STILL:
                return "STILL";
            default:
                return null;
        }
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        if (event == null || event.sensor == null) {
            return;
        }
        if (event.sensor.getType() == Sensor.TYPE_STEP_DETECTOR) {
            long tMs = event.timestamp > 0L
                    ? event.timestamp / 1_000_000L
                    : SystemClock.elapsedRealtime();
            emitStepSample(tMs, 1);
        }
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) {
        // Not needed for step detector.
    }

    private void emitLocationSample(@NonNull Location location) {
        long tMs = location.getElapsedRealtimeNanos() > 0L
                ? location.getElapsedRealtimeNanos() / 1_000_000L
                : SystemClock.elapsedRealtime();

        boolean isMock = isLocationMock(location);
        JSONObject json = new JSONObject();
        try {
            json.put("type", "loc");
            json.put("t", tMs);
            json.put("lat", location.getLatitude());
            json.put("lng", location.getLongitude());
            json.put("acc", location.hasAccuracy() ? location.getAccuracy() : 999.0);
            json.put("mock", isMock);
            dispatchLine(json.toString());
        } catch (JSONException e) {
            Log.e(TAG, "Failed to encode location sample", e);
        }
    }

    private void emitStepSample(long tMs, int count) {
        JSONObject json = new JSONObject();
        try {
            json.put("type", "step");
            json.put("t", tMs);
            json.put("n", count);
            dispatchLine(json.toString());
        } catch (JSONException e) {
            Log.e(TAG, "Failed to encode step sample", e);
        }
    }

    private void emitActivitySample(long tMs, @NonNull String kind) {
        JSONObject json = new JSONObject();
        try {
            json.put("type", "act");
            json.put("t", tMs);
            json.put("kind", kind);
            dispatchLine(json.toString());
        } catch (JSONException e) {
            Log.e(TAG, "Failed to encode activity sample", e);
        }
    }

    private void dispatchLine(@NonNull String jsonLine) {
        TraceListener listener = traceListener;
        if (listener != null) {
            listener.onTraceJsonLine(jsonLine);
        }
    }

    @SuppressWarnings("deprecation")
    public static boolean isLocationMock(@NonNull Location location) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return location.isMock();
        }
        return location.isFromMockProvider();
    }

    private void createNotificationChannel() {
        NotificationManager manager = getSystemService(NotificationManager.class);
        if (manager == null) {
            return;
        }
        NotificationChannel channel = new NotificationChannel(
                CHANNEL_ID,
                "안개 탐험 위치 기록",
                NotificationManager.IMPORTANCE_LOW
        );
        channel.setDescription("탐험 중 걸음과 위치를 기록합니다.");
        manager.createNotificationChannel(channel);
    }

    @NonNull
    private Notification buildNotification() {
        // 런처와 같은 인텐트여야 떠 있는 화면을 새로 만들지 않고 그대로 앞으로 가져온다
        Intent launchIntent = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (launchIntent == null) {
            launchIntent = new Intent(this, MainActivity.class);
        }
        PendingIntent pendingIntent = PendingIntent.getActivity(
                this,
                0,
                launchIntent,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT
        );

        return new NotificationCompat.Builder(this, CHANNEL_ID)
                .setContentTitle(noticeTitle)
                .setContentText(noticeText)
                .setSmallIcon(android.R.drawable.ic_menu_mylocation)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(pendingIntent)
                .addAction(paused ? action("resume", "다시 시작") : action("pause", "일시정지"))
                .addAction(action("stop", "탐험 끝내기"))
                .build();
    }

    @NonNull
    private NotificationCompat.Action action(@NonNull String name, @NonNull String label) {
        Intent intent = new Intent(this, LocationForegroundService.class).setAction(name);
        return new NotificationCompat.Action(
                0,
                label,
                PendingIntent.getService(this, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        );
    }
}
