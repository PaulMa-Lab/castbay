package com.weenas.castbay.ui.screen

// A successful pairing reply is returned only after Android Keystore saved the key.
internal suspend fun requestMirror(
    pin: String?,
    send: suspend (String?) -> String,
    onPaired: () -> Unit
): String {
    val result = send(pin)
    if (pin == null || result != "PAIRED") return result
    onPaired()
    return send(null)
}
