package com.rise.app

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.rise.app.alarm"
    private val INTENT_CHANNEL = "com.rise.app.intent"
    
    // Store initial alarm data if app is launched from alarm
    private var pendingAlarmData: Map<String, Any?>? = null
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Set up MethodChannel for Flutter ↔ Native communication (alarm scheduling)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleAlarm" -> {
                    val alarmId = call.argument<Int>("alarmId")
                    val triggerTime = call.argument<Long>("triggerTime")
                    val missionType = call.argument<String>("missionType")
                    val difficulty = call.argument<Int>("difficulty")
                    val gentleEnabled = call.argument<Boolean>("gentleEnabled") ?: false
                    val gentleDurationMs = call.argument<Int>("gentleDurationMs") ?: 0
                    val smartAlarmEnabled = call.argument<Boolean>("smartAlarmEnabled") ?: false
                    val smartAlarmWindowMinutes = call.argument<Int>("smartAlarmWindowMinutes") ?: 0

                    if (alarmId != null && triggerTime != null && missionType != null && difficulty != null) {
                        // Report whether the OS actually armed the alarm so Dart
                        // can roll back instead of showing a phantom-enabled alarm.
                        val scheduled = AlarmScheduler.scheduleAlarm(
                            context = applicationContext,
                            alarmId = alarmId,
                            triggerTime = triggerTime,
                            missionType = missionType,
                            difficulty = difficulty,
                            gentleEnabled = gentleEnabled,
                            gentleDurationMs = gentleDurationMs,
                            smartAlarmEnabled = smartAlarmEnabled,
                            smartAlarmWindowMinutes = smartAlarmWindowMinutes
                        )
                        result.success(scheduled)
                    } else {
                        result.error("INVALID_ARGS", "Missing required arguments", null)
                    }
                }
                
                "cancelAlarm" -> {
                    val alarmId = call.argument<Int>("alarmId")
                    if (alarmId != null) {
                        AlarmScheduler.cancelAlarm(applicationContext, alarmId)
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "Missing alarm ID", null)
                    }
                }
                
                "stopAlarm" -> {
                    // Stop the alarm service
                    val serviceIntent = Intent(applicationContext, AlarmService::class.java)
                    stopService(serviceIntent)
                    result.success(true)
                }
                
                "scheduleSnooze" -> {
                    val alarmId = call.argument<Int>("alarmId")
                    val triggerTime = call.argument<Long>("triggerTime")
                    val missionType = call.argument<String>("missionType") ?: "math"
                    val difficulty = call.argument<Int>("difficulty") ?: 3
                    val gentleEnabled = call.argument<Boolean>("gentleEnabled") ?: false
                    val gentleDurationMs = call.argument<Int>("gentleDurationMs") ?: 0
                    if (alarmId != null && triggerTime != null) {
                        AlarmScheduler.scheduleSnooze(
                            context = applicationContext,
                            alarmId = alarmId,
                            triggerTime = triggerTime,
                            missionType = missionType,
                            difficulty = difficulty,
                            gentleEnabled = gentleEnabled,
                            gentleDurationMs = gentleDurationMs
                        )
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "Missing snooze arguments", null)
                    }
                }

                "scheduleWakeUpCheck" -> {
                    val alarmId = call.argument<Int>("alarmId")
                    val missionType = call.argument<String>("missionType") ?: "math"
                    val difficulty = call.argument<Int>("difficulty") ?: 3
                    val delaySeconds = call.argument<Int>("delaySeconds") ?: 300
                    if (alarmId != null) {
                        WakeUpCheck.schedule(
                            context = applicationContext,
                            alarmId = alarmId,
                            missionType = missionType,
                            difficulty = difficulty,
                            delayMs = delaySeconds * 1000L
                        )
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "Missing alarm ID", null)
                    }
                }

                "cancelWakeUpCheck" -> {
                    val alarmId = call.argument<Int>("alarmId")
                    if (alarmId != null) {
                        WakeUpCheck.cancel(applicationContext, alarmId)
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "Missing alarm ID", null)
                    }
                }

                // The device's IANA time zone, so Dart can set the timezone
                // package's local location. Without this, zoned notifications
                // (bedtime, snooze) are scheduled in UTC and fire hours off.
                "getDeviceTimeZone" -> {
                    result.success(java.util.TimeZone.getDefault().id)
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
        
        // Keeps the night clock screen on while it is visible (#125).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.rise.app.wakelock").setMethodCallHandler { call, result ->
            when (call.method) {
                "keepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // Set up MethodChannel for receiving alarm launch intents
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INTENT_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialIntent" -> {
                    result.success(pendingAlarmData)
                    pendingAlarmData = null // Clear after sending
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        // No eager launchAlarm push here: on a cold start Dart's handler is not
        // registered yet, so handleIntent retains the data and Dart pulls it via
        // getInitialIntent (#12). A warm start pushes directly from handleIntent.
    }
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Check if launched from alarm ring activity or boot receiver
        handleIntent(intent, coldStart = true)
    }
    
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent, coldStart = false)
    }
    
    private fun handleIntent(intent: Intent?, coldStart: Boolean) {
        // Alarm data is never read from launch intent extras: MainActivity is
        // exported as the launcher, so any app could inject a route/alarmId/
        // difficulty (#93). AlarmRingActivity and BootReceiver are in this
        // process and hand over through InternalLaunch instead.
        if (InternalLaunch.rescheduleRequested) {
            InternalLaunch.rescheduleRequested = false
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                MethodChannel(messenger, CHANNEL).invokeMethod("rescheduleAlarms", null)
            }
            return
        }

        val alarmData = InternalLaunch.alarmData ?: return
        InternalLaunch.alarmData = null

        if (coldStart) {
            // Dart's launchAlarm handler is not registered yet when the
            // engine first configures, so an eager push here is dropped.
            // Retain the data for the getInitialIntent pull that
            // _RiseAppState performs at startup instead (#12).
            pendingAlarmData = alarmData
        } else {
            // Warm start: Dart is already running and listening.
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                MethodChannel(messenger, INTENT_CHANNEL).invokeMethod("launchAlarm", alarmData)
            }
        }
    }
}

/**
 * In-process hand-off from AlarmRingActivity / BootReceiver to MainActivity.
 * Only code inside the app process can set these, unlike intent extras on an
 * exported activity (#93).
 */
object InternalLaunch {
    @Volatile
    var alarmData: Map<String, Any?>? = null

    @Volatile
    var rescheduleRequested: Boolean = false

    fun setAlarm(
        alarmId: Int,
        missionType: String,
        difficulty: Int,
        scheduledTime: Long,
    ) {
        alarmData = mapOf(
            "alarmId" to alarmId,
            "missionType" to missionType,
            "difficulty" to difficulty.coerceIn(1, 5),
            "scheduledTime" to scheduledTime,
        )
    }
}
