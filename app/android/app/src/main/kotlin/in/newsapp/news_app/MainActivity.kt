package `in`.newsapp.news_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createBreakingNewsChannel()
    }

    // The channel id must match push.py (CHANNEL_ID) and the manifest default channel.
    private fun createBreakingNewsChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "breaking_news",
            "Breaking news",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply { description = "Stories that can't wait" }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
