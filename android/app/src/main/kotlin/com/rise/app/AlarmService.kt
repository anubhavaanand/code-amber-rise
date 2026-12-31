package com.rise.app

import android.app.*
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * AlarmService - Foreground service that plays alarm sound
 * This service is nearly impossible to kill and ensures alarm continues ringing
 */
class AlarmService : Service() {
    
    companion object {
        private const val TAG = "AlarmService"
        private const val NOTIFICATION_ID = 1001
        private const val CHANNEL_ID = "alarm_service_channel"
        private const val WAKE_LOCK_TAG = "Rise::AlarmWakeLock"
        private const val PREF_ORIGINAL_VOLUME = "original_volume"
        
        var isRinging = false
            private set
        
        var currentAlarmId = -1
            private set
    }
    
    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    // Null until setMaxVolume captures the device's alarm volume; a missing
    // value must not be "restored" as 0, which would mute the alarm stream
    // permanently (#16).
    private var originalVolume: Int? = null
    private var rampThread: android.os.HandlerThread? = null
    private var pendingGentleEnabled = false
    private var pendingGentleDurationMs = 0
    
    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "AlarmService created")
        
        // Create notification channel for Android O+
        createNotificationChannel()
        
        // Initialize audio manager
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        
        // Initialize vibrator
        vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator

        // If a previous alarm process died while ringing, the saved original
        // alarm volume was never restored; restore it now (#17).
        restorePersistedVolume()
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "AlarmService started")
        
        val alarmId = intent?.getIntExtra(AlarmReceiver.EXTRA_ALARM_ID, -1) ?: -1
        if (alarmId == -1) {
            // A START_STICKY restart arrives with a null intent (or a malformed
            // one). Ringing an unknown alarm forever is worse than stopping
            // (#14). Still satisfy the startForeground() contract first in
            // case we were started through startForegroundService().
            Log.w(TAG, "Missing alarm id; stopping instead of ringing unknown alarm")
            startForeground(NOTIFICATION_ID, createNotification())
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        currentAlarmId = alarmId

        val alarmTime = intent?.getLongExtra(AlarmReceiver.EXTRA_ALARM_TIME, 0L) ?: 0L
        val missionType = intent?.getStringExtra(AlarmReceiver.EXTRA_MISSION_TYPE) ?: "math"
        val difficulty = intent?.getIntExtra(AlarmReceiver.EXTRA_DIFFICULTY, 3) ?: 3
        val gentleEnabled = intent?.getBooleanExtra(AlarmReceiver.EXTRA_GENTLE_ENABLED, false) ?: false
        val gentleDurationMs = intent?.getIntExtra(AlarmReceiver.EXTRA_GENTLE_DURATION_MS, 0) ?: 0
        
        // Start as foreground service (prevents killing). The notification is
        // also the single alarm launch path via its full-screen intent (#34).
        startForeground(
            NOTIFICATION_ID,
            createNotification(alarmId, alarmTime, missionType, difficulty),
        )
        
        // Acquire wake lock (keeps CPU running)
        acquireWakeLock()
        
        isRinging = true
        
        // Start alarm sound asynchronously; the gentle ramp begins once the
        // player is prepared and playing (#167).
        pendingGentleEnabled = gentleEnabled
        pendingGentleDurationMs = gentleDurationMs
        startAlarmSound()
        
        // Set volume to maximum, then apply the gentle gain ramp on top
        setMaxVolume()
        
        // Start vibration
        startVibration()
        
        // START_STICKY can recreate the service with a null intent; the guard
        // above stops it cleanly instead of ringing an unknown alarm (#14).
        return START_STICKY
    }
    
    override fun onBind(intent: Intent?): IBinder? = null
    
    override fun onDestroy() {
        super.onDestroy()
        Log.d(TAG, "AlarmService destroyed")
        // The system tears down the foreground notification when the service
        // is destroyed; don't call stopForeground/stopSelf from here (#95).
        releaseResources()
    }

    /**
     * Stop alarm sound, vibration, and release resources. The service itself
     * is stopped by the caller (or by the system on destroy).
     */
    private fun releaseResources() {
        isRinging = false
        
        // Stop the gentle volume ramp thread
        rampThread?.quitSafely()
        rampThread = null
        
        // Stop media player
        mediaPlayer?.apply {
            if (isPlaying) stop()
            release()
        }
        mediaPlayer = null
        
        // Stop vibration
        vibrator?.cancel()
        
        // Restore original volume
        restoreVolume()
        
        // Release wake lock
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
        
        currentAlarmId = -1
    }
    
    /**
     * Acquire partial wake lock to keep CPU running
     */
    private fun acquireWakeLock() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK or 
            PowerManager.ACQUIRE_CAUSES_WAKEUP or
            PowerManager.ON_AFTER_RELEASE,
            WAKE_LOCK_TAG
        )
        // The alarm can ring indefinitely until the mission is completed, so
        // the lock must not expire after 10 minutes (#15). It is released in
        // releaseResources() (and by the system if the process dies).
        wakeLock?.acquire()
    }
    
    /**
     * Set the alarm stream to maximum volume.
     *
     * The perceived loudness is then controlled purely by the MediaPlayer gain,
     * which is what the gentle ramp below modulates.
     */
    private fun setMaxVolume() {
        audioManager?.let { am ->
            val current = am.getStreamVolume(AudioManager.STREAM_ALARM)
            originalVolume = current
            // Persist the pre-alarm volume so a process death while ringing
            // does not leave the device alarm stream stuck at max (#17).
            prefs().edit().putInt(PREF_ORIGINAL_VOLUME, current).apply()
            val maxVolume = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
            am.setStreamVolume(AudioManager.STREAM_ALARM, maxVolume, 0)
            Log.d(TAG, "Alarm stream volume set to max: $maxVolume")
        }
    }
    
    /**
     * Gentle volume ramp.
     *
     * Ported from Sleep as Android's `GentleAlarmRunnable`:
     * the system stream stays at maximum and the *MediaPlayer gain* is ramped
     * logarithmically, so the alarm starts effectively silent and rises
     * perceptually evenly.
     *
     *   gain(v) = 1 - ln(100 - v) / ln(100)   for v < 100, else 1.0
     *   tick    = durationMs / 100 ms        (one volume unit per tick)
     *
     * Sample gains: v=0 -> 0.000, v=10 -> 0.023, v=50 -> 0.151,
     * v=75 -> 0.301, v=90 -> 0.500, v=99 -> 1.000.
     */
    private fun startGradualVolumeIncrease(gentleEnabled: Boolean, durationMs: Int) {
        val player = mediaPlayer ?: return
        
        if (!gentleEnabled || durationMs <= 0) {
            player.setVolume(1f, 1f)
            return
        }
        
        val step = (durationMs / 100).coerceAtLeast(1).toLong()
        val thread = android.os.HandlerThread("AlarmVolumeRamp").apply { start() }
        rampThread = thread
        val handler = android.os.Handler(thread.looper)
        
        var volume = 0
        handler.post(object : Runnable {
            override fun run() {
                if (!isRinging) return
                
                val gain = if (volume < 100) {
                    (1.0 - Math.log(100.0 - volume) / Math.log(100.0)).toFloat().coerceIn(0f, 1f)
                } else {
                    1f
                }
                mediaPlayer?.setVolume(gain, gain)
                
                volume++
                handler.postDelayed(this, step)
            }
        })
        
        Log.d(TAG, "Gentle volume ramp started: duration=${durationMs}ms, tick=${step}ms")
    }
    
    /**
     * Restore original volume
     */
    private fun restoreVolume() {
        val am = audioManager ?: return
        val volume = originalVolume ?: prefs().getInt(PREF_ORIGINAL_VOLUME, -1)
        if (volume < 0) return
        am.setStreamVolume(AudioManager.STREAM_ALARM, volume, 0)
        originalVolume = null
        prefs().edit().remove(PREF_ORIGINAL_VOLUME).apply()
    }

    /** Restore a volume left at max by a previous alarm process that died. */
    private fun restorePersistedVolume() {
        val am = audioManager ?: return
        val saved = prefs().getInt(PREF_ORIGINAL_VOLUME, -1)
        if (saved < 0) return
        am.setStreamVolume(AudioManager.STREAM_ALARM, saved, 0)
        prefs().edit().remove(PREF_ORIGINAL_VOLUME).apply()
        Log.d(TAG, "Restored alarm stream volume from previous session: $saved")
    }

    private fun prefs() =
        getSharedPreferences("rise_alarm_service", Context.MODE_PRIVATE)
    
    /**
     * Start playing alarm sound.
     *
     * Preparation is asynchronous so a slow/cold media source cannot block the
     * service main thread and delay startForeground/ANR at alarm time (#167).
     */
    private fun startAlarmSound() {
        val player = MediaPlayer()
        mediaPlayer = player
        try {
            // Get default alarm sound
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

            player.setDataSource(applicationContext, alarmUri)

            // Configure audio attributes for alarm
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )

            // Loop indefinitely
            player.isLooping = true

            player.setOnPreparedListener { prepared ->
                if (mediaPlayer !== prepared || !isRinging) return@setOnPreparedListener
                try {
                    prepared.start()
                    startGradualVolumeIncrease(
                        pendingGentleEnabled,
                        pendingGentleDurationMs,
                    )
                    Log.d(TAG, "Alarm sound started")
                } catch (e: IllegalStateException) {
                    Log.e(TAG, "Error starting prepared alarm sound", e)
                }
            }
            player.setOnErrorListener { _, what, extra ->
                Log.e(TAG, "MediaPlayer error what=$what extra=$extra")
                true
            }

            // Prepare off the main thread; onPrepared starts playback.
            player.prepareAsync()

        } catch (e: Exception) {
            Log.e(TAG, "Error starting alarm sound", e)
            if (mediaPlayer === player) mediaPlayer = null
            try {
                player.release()
            } catch (_: Exception) {
            }
        }
    }
    
    /**
     * Start vibration pattern
     */
    private fun startVibration() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Pattern: vibrate 1s, pause 0.5s, repeat
            val pattern = longArrayOf(0, 1000, 500)
            val effect = VibrationEffect.createWaveform(pattern, 0) // 0 = repeat from start
            vibrator?.vibrate(effect)
        } else {
            @Suppress("DEPRECATION")
            val pattern = longArrayOf(0, 1000, 500)
            vibrator?.vibrate(pattern, 0)
        }
        
        Log.d(TAG, "Vibration started")
    }
    
    /**
     * Create the foreground-service notification.
     *
     * It carries a full-screen intent to AlarmRingActivity so the ring screen
     * opens over the lock screen without relying on a background Activity
     * start from AlarmReceiver (#34).
     */
    private fun createNotification(
        alarmId: Int = -1,
        alarmTime: Long = 0L,
        missionType: String = "math",
        difficulty: Int = 3,
    ): Notification {
        val ringIntent = Intent(this, AlarmRingActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_NO_HISTORY
            putExtra(AlarmReceiver.EXTRA_ALARM_ID, alarmId)
            putExtra(AlarmReceiver.EXTRA_ALARM_TIME, alarmTime)
            putExtra(AlarmReceiver.EXTRA_MISSION_TYPE, missionType)
            putExtra(AlarmReceiver.EXTRA_DIFFICULTY, difficulty)
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            alarmId,
            ringIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Alarm Ringing")
            .setContentText("Complete the mission to dismiss")
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(pendingIntent)
            .setFullScreenIntent(pendingIntent, true)
            .build()
    }
    
    /**
     * Create notification channel for Android O+
     */
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Alarm Service",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Keeps alarm ringing in background"
                setSound(null, null) // No sound for service notification
                enableVibration(false)
            }
            
            val notificationManager = getSystemService(NotificationManager::class.java)
            notificationManager.createNotificationChannel(channel)
        }
    }
}
