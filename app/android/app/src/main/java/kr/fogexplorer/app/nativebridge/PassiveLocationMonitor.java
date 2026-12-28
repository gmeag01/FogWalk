package kr.fogexplorer.app.nativebridge;

import android.Manifest;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.location.Address;
import android.location.Geocoder;
import android.location.Location;
import android.os.Build;
import android.os.SystemClock;
import android.util.Log;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.core.app.NotificationCompat;
import androidx.core.content.ContextCompat;

import com.google.android.gms.location.ActivityRecognition;
import com.google.android.gms.location.DetectedActivity;
import com.google.android.gms.location.FusedLocationProviderClient;
import com.google.android.gms.location.LocationRequest;
import com.google.android.gms.location.LocationServices;
import com.google.android.gms.location.Priority;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import kr.fogexplorer.app.MainActivity;

/**
 * 백그라운드 저전력 패시브 감지기 (EXP-1).
 *
 * - FusedLocationProviderClient(PRIORITY_BALANCED_POWER_ACCURACY, 60초/30초/30m) + PendingIntent
 * - ActivityRecognitionClient(60초) + PendingIntent
 * - 프로세스 생존 시에는 Flutter(PassiveExplorationMonitor)로 이벤트를 넘겨 conquest.db/visited_cell 기반으로 판정하고,
 *   프로세스 사망 상태에서는 SharedPreferences 영속 상태 + Geocoder 폴백으로 5분 체류·3분 도보·쿨다운을 처리한다.
 */
public final class PassiveLocationMonitor {
    private static final String TAG = "FogPassiveMonitor";
    private static final String PREFS_NAME = "fog_passive_prefs";
    private static final String CHANNEL_ID = "fog_passive_discovery";
    private static final int DISCOVERY_NOTIFICATION_BASE_ID = 5100;
    private static final int WALK_PROMPT_NOTIFICATION_ID = 5201;

    static final String ACTION_PASSIVE_LOCATION =
            "kr.fogexplorer.app.action.PASSIVE_LOCATION";
    static final String ACTION_PASSIVE_ACTIVITY =
            "kr.fogexplorer.app.action.PASSIVE_ACTIVITY";

    private static final long PASSIVE_INTERVAL_MS = 60_000L;
    private static final long PASSIVE_MIN_INTERVAL_MS = 30_000L;
    private static final float PASSIVE_MIN_DISTANCE_M = 30.0f;
    private static final long PASSIVE_ACTIVITY_INTERVAL_MS = 60_000L;

    private static final long DISCOVERY_STAY_MS = 5 * 60_000L;
    private static final long WALK_PROMPT_MS = 3 * 60_000L;
    private static final long WALK_PROMPT_COOLDOWN_MS = 3 * 60 * 60_000L;

    private static final String KEY_ENABLED = "monitoring_enabled";
    private static final String KEY_VISITED_DONGS = "known_visited_dongs";
    private static final String KEY_NOTIFIED_DONGS = "notified_discovery_dongs";
    private static final String KEY_LAST_WALK_PROMPT_MS = "last_walk_prompt_ms";
    private static final String KEY_STAY_DONG = "stay_dong";
    private static final String KEY_STAY_SINCE_MS = "stay_since_ms";
    private static final String KEY_WALK_SINCE_MS = "walk_since_ms";
    private static final String KEY_LAST_ACTIVITY = "last_activity";
    private static final String KEY_LAST_LAT = "last_lat";
    private static final String KEY_LAST_LNG = "last_lng";
    private static final String KEY_PENDING_SPOTS = "pending_spots_json";

    public interface PassiveEventListener {
        void onPassiveEventJson(@NonNull String jsonLine);
    }

    @Nullable
    private static volatile PassiveEventListener eventListener;

    private PassiveLocationMonitor() {
    }

    public static void setEventListener(@Nullable PassiveEventListener listener) {
        eventListener = listener;
    }

    public static boolean hasActiveListener() {
        return eventListener != null;
    }

    public static boolean isEnabled(@NonNull Context context) {
        return prefs(context).getBoolean(KEY_ENABLED, false);
    }

    public static boolean start(@NonNull Context context) {
        Context app = context.getApplicationContext();
        if (!hasLocationPermission(app)) {
            return false;
        }
        FusedLocationProviderClient locationClient =
                LocationServices.getFusedLocationProviderClient(app);
        LocationRequest request = new LocationRequest.Builder(
                Priority.PRIORITY_BALANCED_POWER_ACCURACY,
                PASSIVE_INTERVAL_MS
        )
                .setMinUpdateIntervalMillis(PASSIVE_MIN_INTERVAL_MS)
                .setMinUpdateDistanceMeters(PASSIVE_MIN_DISTANCE_M)
                .build();

        try {
            locationClient.requestLocationUpdates(request, locationPendingIntent(app));
        } catch (SecurityException e) {
            Log.w(TAG, "패시브 위치 등록 권한 부족", e);
            return false;
        }

        if (hasActivityPermission(app)) {
            try {
                ActivityRecognition.getClient(app)
                        .requestActivityUpdates(
                                PASSIVE_ACTIVITY_INTERVAL_MS,
                                activityPendingIntent(app)
                        );
            } catch (SecurityException e) {
                Log.w(TAG, "패시브 활동 인식 등록 실패", e);
            }
        }

        prefs(app).edit().putBoolean(KEY_ENABLED, true).apply();
        return true;
    }

    public static void stop(@NonNull Context context) {
        Context app = context.getApplicationContext();
        LocationServices.getFusedLocationProviderClient(app)
                .removeLocationUpdates(locationPendingIntent(app));
        if (hasActivityPermission(app)) {
            try {
                ActivityRecognition.getClient(app)
                        .removeActivityUpdates(activityPendingIntent(app));
            } catch (SecurityException ignored) {
            }
        }
        prefs(app).edit()
                .putBoolean(KEY_ENABLED, false)
                .remove(KEY_STAY_DONG)
                .remove(KEY_STAY_SINCE_MS)
                .remove(KEY_WALK_SINCE_MS)
                .apply();
    }

    /** Flutter가 알고 있는 방문 동네 이름 목록을 네이티브 폴백 판정용으로 동기화한다. */
    public static void syncKnownVisitedDongs(
            @NonNull Context context,
            @NonNull List<String> dongNames
    ) {
        Set<String> set = new HashSet<>(dongNames);
        prefs(context).edit().putStringSet(KEY_VISITED_DONGS, set).apply();
    }

    /** 프로세스가 살아있을 때 Flutter로 이벤트를 넘기고, 죽어있으면 네이티브 폴백 판정을 수행한다. */
    static void handleLocationUpdate(@NonNull Context context, @NonNull Location location) {
        if (LocationForegroundService.isLocationMock(location)) {
            return;
        }
        Context app = context.getApplicationContext();
        long nowWallMs = System.currentTimeMillis();
        long elapsedMs = location.getElapsedRealtimeNanos() > 0L
                ? location.getElapsedRealtimeNanos() / 1_000_000L
                : SystemClock.elapsedRealtime();

        prefs(app).edit()
                .putString(KEY_LAST_LAT, Double.toString(location.getLatitude()))
                .putString(KEY_LAST_LNG, Double.toString(location.getLongitude()))
                .apply();

        PassiveEventListener listener = eventListener;
        if (listener != null) {
            try {
                JSONObject obj = new JSONObject();
                obj.put("type", "loc");
                obj.put("t", elapsedMs);
                obj.put("wallMs", nowWallMs);
                obj.put("lat", location.getLatitude());
                obj.put("lng", location.getLongitude());
                obj.put("acc", location.hasAccuracy() ? location.getAccuracy() : 999.0);
                obj.put("mock", false);
                listener.onPassiveEventJson(obj.toString());
            } catch (JSONException ignored) {
            }
            return;
        }

        // 프로세스 사망 복구 경로: Geocoder로 행정동명을 조회해 5분 체류 여부를 판정한다.
        evaluateFallbackLocation(app, location.getLatitude(), location.getLongitude(), nowWallMs);
    }

    static void handleActivityUpdate(@NonNull Context context, int detectedType) {
        String kind = LocationForegroundService.mapActivityKind(detectedType);
        if (kind == null) {
            return;
        }
        Context app = context.getApplicationContext();
        long nowWallMs = System.currentTimeMillis();
        long elapsedMs = SystemClock.elapsedRealtime();

        PassiveEventListener listener = eventListener;
        if (listener != null) {
            try {
                JSONObject obj = new JSONObject();
                obj.put("type", "act");
                obj.put("t", elapsedMs);
                obj.put("wallMs", nowWallMs);
                obj.put("kind", kind);
                listener.onPassiveEventJson(obj.toString());
            } catch (JSONException ignored) {
            }
            return;
        }

        evaluateFallbackActivity(app, kind, nowWallMs);
    }

    private static void evaluateFallbackLocation(
            @NonNull Context app,
            double lat,
            double lng,
            long nowWallMs
    ) {
        String dongName = resolveDongNameFallback(app, lat, lng);
        if (dongName == null || dongName.isEmpty()) {
            return;
        }
        SharedPreferences sp = prefs(app);
        Set<String> visited = sp.getStringSet(KEY_VISITED_DONGS, new HashSet<>());
        Set<String> notified = new HashSet<>(sp.getStringSet(KEY_NOTIFIED_DONGS, new HashSet<>()));
        if (visited.contains(dongName) || notified.contains(dongName)) {
            sp.edit().remove(KEY_STAY_DONG).remove(KEY_STAY_SINCE_MS).apply();
            return;
        }

        String prevDong = sp.getString(KEY_STAY_DONG, null);
        long staySince = sp.getLong(KEY_STAY_SINCE_MS, 0L);
        if (!dongName.equals(prevDong) || staySince <= 0L) {
            sp.edit()
                    .putString(KEY_STAY_DONG, dongName)
                    .putLong(KEY_STAY_SINCE_MS, nowWallMs)
                    .apply();
            return;
        }

        if (nowWallMs - staySince >= DISCOVERY_STAY_MS) {
            notified.add(dongName);
            String id = UUID.randomUUID().toString();
            enqueuePendingSpot(app, id, lat, lng, dongName, nowWallMs, null);
            sp.edit()
                    .putStringSet(KEY_NOTIFIED_DONGS, notified)
                    .remove(KEY_STAY_DONG)
                    .remove(KEY_STAY_SINCE_MS)
                    .apply();
            notifyDiscovery(app, id, dongName, null);
        }
    }

    private static void evaluateFallbackActivity(
            @NonNull Context app,
            @NonNull String kind,
            long nowWallMs
    ) {
        SharedPreferences sp = prefs(app);
        boolean walking = "WALKING".equals(kind) || "ON_FOOT".equals(kind);
        if (!walking) {
            sp.edit().putString(KEY_LAST_ACTIVITY, kind).remove(KEY_WALK_SINCE_MS).apply();
            return;
        }
        long walkSince = sp.getLong(KEY_WALK_SINCE_MS, 0L);
        if (walkSince <= 0L) {
            sp.edit()
                    .putString(KEY_LAST_ACTIVITY, kind)
                    .putLong(KEY_WALK_SINCE_MS, nowWallMs)
                    .apply();
            return;
        }
        long lastPrompt = sp.getLong(KEY_LAST_WALK_PROMPT_MS, 0L);
        if (nowWallMs - walkSince >= WALK_PROMPT_MS
                && (lastPrompt <= 0L || nowWallMs - lastPrompt >= WALK_PROMPT_COOLDOWN_MS)) {
            sp.edit()
                    .putString(KEY_LAST_ACTIVITY, kind)
                    .putLong(KEY_LAST_WALK_PROMPT_MS, nowWallMs)
                    .remove(KEY_WALK_SINCE_MS)
                    .apply();
            notifyWalkPrompt(app, null);
        }
    }

    @Nullable
    @SuppressWarnings("deprecation")
    private static String resolveDongNameFallback(
            @NonNull Context app,
            double lat,
            double lng
    ) {
        if (!Geocoder.isPresent()) {
            return null;
        }
        try {
            Geocoder geocoder = new Geocoder(app, Locale.KOREA);
            List<Address> list = geocoder.getFromLocation(lat, lng, 1);
            if (list == null || list.isEmpty()) {
                return null;
            }
            Address addr = list.get(0);
            if (addr.getSubLocality() != null && !addr.getSubLocality().isEmpty()) {
                return addr.getSubLocality();
            }
            if (addr.getThoroughfare() != null && !addr.getThoroughfare().isEmpty()) {
                return addr.getThoroughfare();
            }
        } catch (Exception ignored) {
        }
        return null;
    }

    public static void notifyDiscovery(
            @NonNull Context context,
            @NonNull String spotId,
            @NonNull String dongName,
            @Nullable String customTitle
    ) {
        Context app = context.getApplicationContext();
        if (!hasNotificationPermission(app)) {
            return;
        }
        ensureChannel(app);
        String body = (customTitle != null && !customTitle.isEmpty())
                ? customTitle
                : dongName + "에서 5분 이상 머물렀어요. 탐험을 시작해 안개를 걷어 보세요.";
        NotificationCompat.Builder builder = new NotificationCompat.Builder(app, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_menu_mylocation)
                .setContentTitle("새로운 동네를 발견했어요!")
                .setContentText(body)
                .setContentIntent(launchAppIntent(app))
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT);

        NotificationManager nm =
                (NotificationManager) app.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm != null) {
            nm.notify(DISCOVERY_NOTIFICATION_BASE_ID + Math.abs(spotId.hashCode() % 1000), builder.build());
        }
    }

    public static void notifyWalkPrompt(
            @NonNull Context context,
            @Nullable String dongName
    ) {
        Context app = context.getApplicationContext();
        if (!hasNotificationPermission(app)) {
            return;
        }
        ensureChannel(app);
        String area = (dongName != null && !dongName.isEmpty()) ? dongName + "의 " : "";
        NotificationCompat.Builder builder = new NotificationCompat.Builder(app, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_menu_directions)
                .setContentTitle("안개 속을 걷고 계시네요!")
                .setContentText(area + "아직 열리지 않은 길을 걷고 있어요. 탐험을 켜 볼까요?")
                .setContentIntent(launchAppIntent(app))
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT);

        NotificationManager nm =
                (NotificationManager) app.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm != null) {
            nm.notify(WALK_PROMPT_NOTIFICATION_ID, builder.build());
        }
    }

    public static List<Map<String, Object>> drainPendingSpots(@NonNull Context context) {
        SharedPreferences sp = prefs(context);
        String raw = sp.getString(KEY_PENDING_SPOTS, null);
        List<Map<String, Object>> out = new ArrayList<>();
        if (raw == null || raw.isEmpty()) {
            return out;
        }
        try {
            JSONArray arr = new JSONArray(raw);
            for (int i = 0; i < arr.length(); i++) {
                JSONObject o = arr.optJSONObject(i);
                if (o == null) continue;
                Map<String, Object> item = new HashMap<>();
                item.put("id", o.optString("id"));
                item.put("lat", o.optDouble("lat"));
                item.put("lng", o.optDouble("lng"));
                item.put("dongName", o.optString("dongName"));
                item.put("discoveredAtMs", o.optLong("discoveredAtMs"));
                if (o.has("title") && !o.isNull("title")) {
                    item.put("title", o.optString("title"));
                }
                out.add(item);
            }
        } catch (JSONException ignored) {
        }
        sp.edit().remove(KEY_PENDING_SPOTS).apply();
        return out;
    }

    private static void enqueuePendingSpot(
            @NonNull Context app,
            @NonNull String id,
            double lat,
            double lng,
            @NonNull String dongName,
            long discoveredAtMs,
            @Nullable String title
    ) {
        SharedPreferences sp = prefs(app);
        String raw = sp.getString(KEY_PENDING_SPOTS, "[]");
        try {
            JSONArray arr = new JSONArray(raw);
            JSONObject obj = new JSONObject();
            obj.put("id", id);
            obj.put("lat", lat);
            obj.put("lng", lng);
            obj.put("dongName", dongName);
            obj.put("discoveredAtMs", discoveredAtMs);
            if (title != null) {
                obj.put("title", title);
            }
            arr.put(obj);
            sp.edit().putString(KEY_PENDING_SPOTS, arr.toString()).apply();
        } catch (JSONException ignored) {
        }
    }

    private static void ensureChannel(@NonNull Context app) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        NotificationManager nm =
                (NotificationManager) app.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null || nm.getNotificationChannel(CHANNEL_ID) != null) {
            return;
        }
        NotificationChannel ch = new NotificationChannel(
                CHANNEL_ID,
                "패시브 동네 발견·탐험 유도",
                NotificationManager.IMPORTANCE_DEFAULT
        );
        nm.createNotificationChannel(ch);
    }

    private static PendingIntent launchAppIntent(@NonNull Context app) {
        Intent open = new Intent(app, MainActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        return PendingIntent.getActivity(
                app,
                5001,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );
    }

    private static PendingIntent locationPendingIntent(@NonNull Context app) {
        Intent intent = new Intent(app, PassiveUpdateReceiver.class)
                .setAction(ACTION_PASSIVE_LOCATION);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT
                | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
                        ? PendingIntent.FLAG_MUTABLE
                        : 0);
        return PendingIntent.getBroadcast(app, 5101, intent, flags);
    }

    private static PendingIntent activityPendingIntent(@NonNull Context app) {
        Intent intent = new Intent(app, PassiveUpdateReceiver.class)
                .setAction(ACTION_PASSIVE_ACTIVITY);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT
                | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
                        ? PendingIntent.FLAG_MUTABLE
                        : 0);
        return PendingIntent.getBroadcast(app, 5102, intent, flags);
    }

    private static SharedPreferences prefs(@NonNull Context context) {
        return context.getApplicationContext()
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    private static boolean hasLocationPermission(@NonNull Context context) {
        return ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION)
                == PackageManager.PERMISSION_GRANTED
                || ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION)
                == PackageManager.PERMISSION_GRANTED;
    }

    private static boolean hasActivityPermission(@NonNull Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return true;
        }
        return ContextCompat.checkSelfPermission(context, Manifest.permission.ACTIVITY_RECOGNITION)
                == PackageManager.PERMISSION_GRANTED;
    }

    private static boolean hasNotificationPermission(@NonNull Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true;
        }
        return ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS)
                == PackageManager.PERMISSION_GRANTED;
    }
}
