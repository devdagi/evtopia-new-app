package com.evtopia.services;

import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import android.content.pm.ApplicationInfo;
import android.util.Log;

public class MyFirebaseMessagingService extends FirebaseMessagingService {

    private static final String TAG = "MyFirebaseMsgService";

    private boolean isDebuggableApp() {
        return (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
    }

    @Override
    public void onMessageReceived(RemoteMessage remoteMessage) {
        if (isDebuggableApp()) {
            Log.d(TAG, "Message received.");
        }
    }

    @Override
    public void onNewToken(String token) {
        if (isDebuggableApp()) {
            Log.d(TAG, "FCM token refreshed.");
        }
    }
}
