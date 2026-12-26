package com.clupai.force.engine

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HoldTest {
    @Test
    fun aNewPhoneWithNotificationsOffIsAsked() {
        assertTrue(asksToNotify(33, allowed = false, refused = false))
        assertTrue(asksToNotify(37, allowed = false, refused = false))
    }

    @Test
    fun android12IsNeverAsked() {
        assertFalse(asksToNotify(31, allowed = false, refused = false))
        assertFalse(asksToNotify(32, allowed = false, refused = false))
    }

    @Test
    fun aPhoneThatAllowsThemIsNotAsked() {
        assertFalse(asksToNotify(34, allowed = true, refused = false))
    }

    @Test
    fun aNoIsNotAskedAgain() {
        assertFalse(asksToNotify(34, allowed = false, refused = true))
    }
}
