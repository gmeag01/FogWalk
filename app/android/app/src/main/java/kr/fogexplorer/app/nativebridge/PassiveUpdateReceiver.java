package kr.fogexplorer.app.nativebridge;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.location.Location;

import com.google.android.gms.location.ActivityRecognitionResult;
import com.google.android.gms.location.LocationResult;

/**
 * FusedLocation / ActivityRecognition PendingIntent 수신 리시버.
 * 앱 프로세스가 종료된 상태에서도 시스템이 이 리시버를 깨워 패시브 감지를 이어간다.
 */
public final class PassiveUpdateReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        if (context == null || intent == null) {
            return;
        }
        String action = intent.getAction();
        if (PassiveLocationMonitor.ACTION_PASSIVE_LOCATION.equals(action)) {
            if (LocationResult.hasResult(intent)) {
                LocationResult result = LocationResult.extractResult(intent);
                if (result != null) {
                    Location latest = result.getLastLocation();
                    if (latest != null) {
                        PassiveLocationMonitor.handleLocationUpdate(context, latest);
                    }
                }
            }
        } else if (PassiveLocationMonitor.ACTION_PASSIVE_ACTIVITY.equals(action)) {
            if (ActivityRecognitionResult.hasResult(intent)) {
                ActivityRecognitionResult result = ActivityRecognitionResult.extractResult(intent);
                if (result != null) {
                    PassiveLocationMonitor.handleActivityUpdate(
                            context,
                            result.getMostProbableActivity().getType()
                    );
                }
            }
        }
    }
}
