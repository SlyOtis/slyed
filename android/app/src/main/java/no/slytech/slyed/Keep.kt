package no.slytech.slyed

import android.content.Context

class Keep(context: Context) {
    private val held = context.getSharedPreferences("machine", Context.MODE_PRIVATE)

    var local: String
        get() = held.getString("local", "") ?: ""
        set(value) = held.edit().putString("local", value).apply()

    var remote: String
        get() = held.getString("remote", "") ?: ""
        set(value) = held.edit().putString("remote", value).apply()

    var token: String
        get() = held.getString("token", "") ?: ""
        set(value) = held.edit().putString("token", value).apply()
}
