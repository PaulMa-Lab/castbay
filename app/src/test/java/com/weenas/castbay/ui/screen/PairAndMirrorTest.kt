package com.weenas.castbay.ui.screen

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test

class PairAndMirrorTest {
    @Test fun pairThenMirrorOnce() = runBlocking {
        val order = mutableListOf<String>()
        val result = requestMirror("123456", {
            if (it != null) { order.add("pair"); "PAIRED" }
            else { order.add("cast"); "ACCEPTED" }
        }) { order.add("saved") }
        assertEquals(listOf("pair", "saved", "cast"), order)
        assertEquals("ACCEPTED", result)
    }

    @Test fun noCastAfterFailure() = runBlocking {
        for (error in listOf("CODE","AUTH","LOCKED","ERROR")) {
            val result = requestMirror("123456", { check(it != null); error }) { error("unexpected pairing") }
            assertEquals(error, result)
        }
    }

    @Test fun noImplicitRetry() = runBlocking {
        for (pin in listOf(null,"123456")) {
            var count = 0
            val result = requestMirror(pin, {
                if (it != null) "PAIRED" else { count++; "OTHER" }
            }) {}
            assertEquals(1, count)
            assertEquals("OTHER", result)
        }
    }
}
