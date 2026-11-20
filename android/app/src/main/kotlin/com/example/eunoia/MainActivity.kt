package com.example.eunoia

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockScreenFor(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        showOverLockScreenFor(intent)
    }

    /**
     * A care reminder alarm (full-screen notification) opens the app over the lock screen and
     * turns the screen on, so the reminder screen shows straight away. A normal launch does not,
     * so the rest of the app stays behind the lock screen.
     */
    private fun showOverLockScreenFor(intent: Intent?) {
        val fromNotification = intent?.action == "SELECT_NOTIFICATION" // flutter_local_notifications
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(fromNotification)
            setTurnScreenOn(fromNotification)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            @Suppress("DEPRECATION")
            if (fromNotification) window.addFlags(flags) else window.clearFlags(flags)
        }
    }
}
