package com.evtopia.services;

import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import android.util.Log;
import com.evtopia.BuildConfig;

public class MyFirebaseMessagingService extends FirebaseMessagingService {

    private static final String TAG = "MyFirebaseMsgService";

    @Override
    public void onMessageReceived(RemoteMessage remoteMessage) {
        if (BuildConfig.DEBUG) {
            Log.d(TAG, "Message received.");
        }
    }

    @Override
    public void onNewToken(String token) {
        if (BuildConfig.DEBUG) {
            Log.d(TAG, "FCM token refreshed.");
        }
    }
}
