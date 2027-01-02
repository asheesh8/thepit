package com.asheesh8.tradejournal

import com.asheesh8.tradejournal.data.sync.Server

/** ThePit's server. Signing in appears once both are filled in, and nothing can be sent before that. */
object ServerSettings {
    private val address: String? = null
    /** The publishable key, which the website already shows to everyone. Never the secret one. */
    private const val KEY = ""
    val server: Server?
        get() = address?.let { Server(it, KEY) }

    /** Null until there is one, and then no message reaches a closed phone. */
    val google: GoogleProject? = null
}

/** Google's names for this app, from its Firebase page. Every app carries its own openly, so none is a secret. */
class GoogleProject(val id: String, val appId: String, val apiKey: String, val senderId: String)
