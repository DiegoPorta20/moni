package com.example.moni_mobile

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Cola local de notificaciones de Interbank (Plin, tarjetas, transferencias)
 * pendientes de subir a Supabase.
 *
 * El servicio de notificaciones escribe aquí aunque la app esté cerrada, y la
 * app la vacía cuando se abre o al sincronizar. Solo se guardan notificaciones
 * de Interbank: las de otras apps se descartan sin guardarse.
 *
 * Además guarda las últimas [MAX_RECENT] capturadas en un historial aparte, que
 * no se vacía al subir. La app lo muestra en Ajustes para copiar el texto real
 * de una notificación cuando el parser no la entiende.
 */
object NotificationQueue {
    private const val PREFS = "moni_notifications"
    private const val KEY = "queue"
    private const val KEY_RECENT = "recent"
    private const val MAX_ITEMS = 300
    private const val MAX_RECENT = 40

    private val BANK_PACKAGES = setOf("pe.com.interbank.mobilebanking")

    fun isBank(packageName: String?): Boolean {
        if (packageName == null) return false
        return packageName in BANK_PACKAGES || packageName.contains("interbank", ignoreCase = true)
    }

    @Synchronized
    fun add(context: Context, id: String, packageName: String, title: String, text: String, postedAt: Long) {
        val item = JSONObject()
            .put("id", id)
            .put("package", packageName)
            .put("title", title)
            .put("text", text)
            .put("postedAt", postedAt)
        append(context, KEY, item, MAX_ITEMS)
        append(context, KEY_RECENT, item, MAX_RECENT)
    }

    @Synchronized
    fun read(context: Context): String = load(context, KEY).toString()

    @Synchronized
    fun readRecent(context: Context): String = load(context, KEY_RECENT).toString()

    @Synchronized
    fun clearRecent(context: Context) = save(context, KEY_RECENT, JSONArray())

    @Synchronized
    fun remove(context: Context, ids: Collection<String>) {
        if (ids.isEmpty()) return
        val items = load(context, KEY)
        val kept = JSONArray()
        for (i in 0 until items.length()) {
            val item = items.getJSONObject(i)
            if (item.optString("id") !in ids) kept.put(item)
        }
        save(context, KEY, kept)
    }

    /** Agrega [item] si su id no está, y deja solo los [max] más recientes. */
    private fun append(context: Context, key: String, item: JSONObject, max: Int) {
        val items = load(context, key)
        val id = item.optString("id")
        for (i in 0 until items.length()) {
            if (items.getJSONObject(i).optString("id") == id) return
        }
        items.put(item)
        val trimmed = JSONArray()
        val start = maxOf(0, items.length() - max)
        for (i in start until items.length()) trimmed.put(items.get(i))
        save(context, key, trimmed)
    }

    private fun load(context: Context, key: String): JSONArray {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(key, null)
        return try {
            if (raw == null) JSONArray() else JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }

    private fun save(context: Context, key: String, items: JSONArray) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(key, items.toString())
            .apply()
    }
}
