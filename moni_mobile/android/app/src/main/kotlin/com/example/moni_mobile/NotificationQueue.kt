package com.example.moni_mobile

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Cola local de notificaciones de Yape pendientes de subir a Supabase.
 *
 * El servicio de notificaciones escribe aquí aunque la app esté cerrada, y la
 * app la vacía cuando se abre o al sincronizar. Solo se guardan notificaciones
 * de Yape: las de otras apps se descartan sin guardarse.
 */
object NotificationQueue {
    private const val PREFS = "moni_notifications"
    private const val KEY = "queue"
    private const val MAX_ITEMS = 300

    private val YAPE_PACKAGES = setOf("com.bcp.innovacxion.yapeapp")

    fun isYape(packageName: String?): Boolean {
        if (packageName == null) return false
        return packageName in YAPE_PACKAGES || packageName.contains("yape", ignoreCase = true)
    }

    @Synchronized
    fun add(context: Context, id: String, packageName: String, title: String, text: String, postedAt: Long) {
        val items = load(context)
        for (i in 0 until items.length()) {
            if (items.getJSONObject(i).optString("id") == id) return
        }
        items.put(
            JSONObject()
                .put("id", id)
                .put("package", packageName)
                .put("title", title)
                .put("text", text)
                .put("postedAt", postedAt)
        )
        // Si la app no se abre en mucho tiempo, se quedan las más recientes.
        val trimmed = JSONArray()
        val start = maxOf(0, items.length() - MAX_ITEMS)
        for (i in start until items.length()) trimmed.put(items.get(i))
        save(context, trimmed)
    }

    @Synchronized
    fun read(context: Context): String = load(context).toString()

    @Synchronized
    fun remove(context: Context, ids: Collection<String>) {
        if (ids.isEmpty()) return
        val items = load(context)
        val kept = JSONArray()
        for (i in 0 until items.length()) {
            val item = items.getJSONObject(i)
            if (item.optString("id") !in ids) kept.put(item)
        }
        save(context, kept)
    }

    private fun load(context: Context): JSONArray {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
        return try {
            if (raw == null) JSONArray() else JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }

    private fun save(context: Context, items: JSONArray) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, items.toString())
            .apply()
    }
}
