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
        
        var isRinging = false
            private set
        
        var currentAlarmId = -1
            private set
    }
    
    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioManager: AudioManager? = null
    private var originalVolume: Int = 0
    private var rampThread: android.os.HandlerThread? = null
    
    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "AlarmService created")
        
        // Create notification channel for Android O+
        createNotificationChannel()
        
        // Initialize audio manager
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        
        // Initialize vibrator
        vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "AlarmService started")
        
        val alarmId = intent?.getIntExtra(AlarmReceiver.EXTRA_ALARM_ID, -1) ?: -1
        currentAlarmId = alarmId
        
        val gentleEnabled = intent?.getBooleanExtra(AlarmReceiver.EXTRA_GENTLE_ENABLED, false) ?: false
        val gentleDurationMs = intent?.getIntExtra(AlarmReceiver.EXTRA_GENTLE_DURATION_MS, 0) ?: 0
        
        // Start as foreground service (prevents killing)
        startForeground(NOTIFICATION_ID, createNotification())
        
        // Acquire wake lock (keeps CPU running)
        acquireWakeLock()
        
        isRinging = true
        
        // Start alarm sound before the ramp, which drives the MediaPlayer gain
        startAlarmSound()
        
        // Set volume to maximum, then apply the gentle gain ramp on top
        setMaxVolume()
        startGradualVolumeIncrease(gentleEnabled, gentleDurationMs)
        
        // Start vibration
        startVibration()
        
        // START_STICKY ensures service is recreated if killed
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
        wakeLock?.acquire(10 * 60 * 1000L) // 10 minutes max
    }
    
    /**
     * Set the alarm stream to maximum volume.
     *
     * The perceived loudness is then controlled purely by the MediaPlayer gain,
     * which is what the gentle ramp below modulates.
     */
    private fun setMaxVolume() {
        audioManager?.let { am ->
            originalVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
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
        audioManager?.setStreamVolume(
            AudioManager.STREAM_ALARM,
            originalVolume,
            0
        )
    }
    
    /**
     * Start playing alarm sound
     */
    private fun startAlarmSound() {
        try {
            // Get default alarm sound
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            
            mediaPlayer = MediaPlayer().apply {
                setDataSource(applicationContext, alarmUri)
                
                // Configure audio attributes for alarm
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                
                // Loop indefinitely
                isLooping = true
                
                // Prepare and start
                prepare()
                start()
            }
            
            Log.d(TAG, "Alarm sound started")
            
        } catch (e: Exception) {
            Log.e(TAG, "Error starting alarm sound", e)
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
     * Create notification for foreground service
     */
    private fun createNotification(): Notification {
        val contentIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            contentIntent,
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
