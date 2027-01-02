package com.asheesh8.tradejournal.data.calls

import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.channels.Channel
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener

/** A connection that stays open and carries words both ways. */
interface LiveSocket {
    fun send(text: String)

    /** Waits for the next words. Throws once the connection is gone. */
    suspend fun receive(): String

    fun close()

    companion object {
        private val client by lazy {
            OkHttpClient.Builder().connectTimeout(15, TimeUnit.SECONDS).build()
        }

        /** Throws when nobody answers. */
        suspend fun overTheNetwork(address: String): LiveSocket {
            val socket = NetworkSocket()
            socket.line = client.newWebSocket(Request.Builder().url(address).build(), socket)
            try {
                socket.opened.await()
            } catch (stop: CancellationException) {
                socket.line.cancel()
                throw stop
            }
            return socket
        }
    }
}

private class NetworkSocket : WebSocketListener(), LiveSocket {
    val opened = CompletableDeferred<Unit>()
    lateinit var line: WebSocket
    private val heard = Channel<String>(Channel.UNLIMITED)

    override fun send(text: String) {
        line.send(text)
    }

    override suspend fun receive() = heard.receive()

    override fun close() {
        // The polite way waits for an answer, which a dead line never gives.
        line.close(NORMAL, null)
        end(IOException("Closed here"))
    }

    override fun onOpen(webSocket: WebSocket, response: Response) {
        opened.complete(Unit)
    }

    override fun onMessage(webSocket: WebSocket, text: String) {
        heard.trySend(text)
    }

    override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
        webSocket.close(NORMAL, null)
        end(IOException("Closed there: $code"))
    }

    override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
        end(IOException(t))
    }

    private fun end(why: IOException) {
        opened.completeExceptionally(why)
        heard.close(why)
    }

    private companion object {
        const val NORMAL = 1000
    }
}
