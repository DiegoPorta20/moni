package com.example.moni_mobile

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Android mantiene vivo este servicio mientras el permiso "Acceso a
 * notificaciones" esté activo, aunque Moni esté cerrada. Guarda las
 * notificaciones de Interbank en [NotificationQueue]; ignora las demás.
 */
class MoniNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        // Recoge las notificaciones de Interbank que ya estaban en la bandeja.
        try {
            activeNotifications?.forEach { capture(it) }
        } catch (_: Exception) {
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        capture(sbn)
    }

    private fun capture(sbn: StatusBarNotification) {
        if (!NotificationQueue.isBank(sbn.packageName)) return
        val notification = sbn.notification ?: return
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val extras = notification.extras ?: return
        val title = (extras.getCharSequence(Notification.EXTRA_TITLE_BIG)
            ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString().orEmpty()
        var text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (text.isBlank()) {
            // Estilo "bandeja": el contenido viene en varias líneas.
            text = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
                ?.joinToString("\n").orEmpty()
        }
        if (title.isBlank() && text.isBlank()) return

        // "when" no cambia si el banco actualiza la misma notificación: evita duplicados.
        val postedAt = if (notification.`when` > 0) notification.`when` else sbn.postTime
        val id = "${sbn.packageName}|${sbn.id}|${sbn.tag.orEmpty()}|$postedAt"
        NotificationQueue.add(applicationContext, id, sbn.packageName, title, text, postedAt)
    }
}
