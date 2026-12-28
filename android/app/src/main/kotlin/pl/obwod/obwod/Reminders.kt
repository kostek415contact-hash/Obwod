package pl.obwod.obwod

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** Przypomnienia o przeglądach: zwykłe alarmy, bez dokładnej godziny. */
object Reminders {
    private const val CHANNEL = "przeglady"

    fun replace(context: Context, items: List<Map<String, Any>>) {
        val json = JSONArray()
        for (item in items) json.put(JSONObject(item))
        val prefs = context.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)
        cancel(context, prefs.getInt("count", 0))
        prefs.edit().putString("items", json.toString()).putInt("count", json.length()).apply()
        schedule(context)
    }

    private fun cancel(context: Context, count: Int) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (i in 0 until count) alarms.cancel(intent(context, i, null))
    }

    fun schedule(context: Context) {
        val prefs = context.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)
        val items = JSONArray(prefs.getString("items", "[]") ?: "[]")
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (i in 0 until items.length()) {
            val item = items.getJSONObject(i)
            val at = item.getLong("at")
            if (at > System.currentTimeMillis()) {
                alarms.set(AlarmManager.RTC_WAKEUP, at, intent(context, i, item))
            }
        }
    }

    private fun intent(context: Context, id: Int, item: JSONObject?): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java)
            .putExtra("id", id)
            .putExtra("title", item?.optString("title"))
            .putExtra("text", item?.optString("text"))
        return PendingIntent.getBroadcast(
            context, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun show(context: Context, id: Int, title: String, text: String) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Przeglądy", NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
        builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
        if (open != null) {
            builder.setContentIntent(
                PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE)
            )
        }
        manager.notify(id, builder.build())
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // po restarcie telefonu system kasuje alarmy
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            Reminders.schedule(context)
            return
        }
        Reminders.show(
            context,
            intent.getIntExtra("id", 0),
            intent.getStringExtra("title") ?: return,
            intent.getStringExtra("text") ?: ""
        )
    }
}
