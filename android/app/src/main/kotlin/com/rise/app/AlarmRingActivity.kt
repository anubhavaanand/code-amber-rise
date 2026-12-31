package com.rise.app

import android.app.Activity
import android.os.Bundle
import android.util.Log
import android.view.WindowManager

// A plain Activity, not AppCompatActivity: this is a trampoline that forwards
// to Flutter and finishes, so it needs none of AppCompat. Using AppCompatActivity
// would require an AppCompat-descendant theme, but AlarmTheme parents a platform
// fullscreen theme and would crash the activity on launch.
class AlarmRingActivity : Activity() {

    companion object {
        private const val TAG = "AlarmRingActivity"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Make activity full-screen and show over lock screen
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        )
        
        // Get alarm details from intent
        val alarmId = intent.getIntExtra(AlarmReceiver.EXTRA_ALARM_ID, -1)
        val missionType = intent.getStringExtra(AlarmReceiver.EXTRA_MISSION_TYPE) ?: "math"
        val difficulty = intent.getIntExtra(AlarmReceiver.EXTRA_DIFFICULTY, 3)
        val scheduledTime = intent.getLongExtra(AlarmReceiver.EXTRA_ALARM_TIME, 0L)
        
        // Launch Flutter app with alarm details
        val flutterIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (flutterIntent == null) {
            // No launcher activity for our own package: nothing to forward to.
            // Finish cleanly instead of calling startActivity(null) (#96).
            Log.w(TAG, "No launch intent for $packageName; finishing")
            finish()
            return
        }
        flutterIntent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        flutterIntent.putExtra("route", "/alarm-ring")
        flutterIntent.putExtra("alarmId", alarmId)
        flutterIntent.putExtra("missionType", missionType)
        flutterIntent.putExtra("difficulty", difficulty)
        flutterIntent.putExtra("scheduledTime", scheduledTime)

        startActivity(flutterIntent)
        finish()
    }
}
