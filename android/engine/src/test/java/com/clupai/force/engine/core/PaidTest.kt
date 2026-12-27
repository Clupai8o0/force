package com.clupai.force.engine.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class PaidTest {
    private fun body() = JSONObject("""{"free":false,"buyer":"01234567-89ab-cdef-0123-456789abcdef","until":1790000000000,"month":63,"pack":40,"sizes":{"month":100,"pack":50}}""")

    private fun paid(body: String): Server.Paid = requireNotNull(Server.at("https://example.invalid", Fetcher { _, _, _, _ ->
        Reply(200, body)
    })).paid("made-up-token")

    private fun unreadable(body: String) {
        val error = assertThrows(ModelException::class.java) { paid(body) }
        assertEquals("bad", error.why)
        assertTrue(error.server)
        assertNull(error.cause)
    }

    @Test
    fun freeNeedsNothingElseAndOnlyABooleanCounts() {
        assertEquals(Server.Paid(free = true), paid("""{"free":true}"""))
        for (value in listOf("true", 1, JSONObject.NULL, JSONObject())) {
            unreadable(body().put("free", value).toString())
        }
        unreadable(body().apply { remove("free") }.toString())
    }

    @Test
    fun aMonthAndPacksAreReadWithoutDecidingWhoHasPaid() {
        assertEquals(Server.Paid(false, 1790000000000, 63, 40), paid(body().toString()))
        val none = body().put("until", JSONObject.NULL).put("month", 0).put("pack", 0)
        assertEquals(Server.Paid(false), paid(none.toString()))
        assertTrue(paid("""{"free":true}""").hasAsks)
        assertFalse(paid(none.toString()).hasAsks)
        assertTrue(paid(none.put("pack", 1).toString()).hasAsks)
        assertTrue(paid(none.put("pack", 0).put("month", 1).toString()).hasAsks)
    }

    @Test
    fun everyPartIsRequiredEvenWhenAndroidDoesNotUseIt() {
        for (field in listOf("buyer", "until", "month", "pack", "sizes")) {
            unreadable(body().apply { remove(field) }.toString())
        }
        for (field in listOf("month", "pack")) {
            unreadable(body().apply { getJSONObject("sizes").remove(field) }.toString())
        }
        for (value in listOf(JSONObject.NULL, false, 1, "", "1-1-1-1-1", "0123456789abcdef0123456789abcdef")) {
            unreadable(body().put("buyer", value).toString())
        }
        for (value in listOf(JSONObject.NULL, false, 1, "sizes", org.json.JSONArray())) {
            unreadable(body().put("sizes", value).toString())
        }
    }

    @Test
    fun countsAndTimeAreWholeNonnegativeNumbersWithoutCoercion() {
        for (field in listOf("until", "month", "pack")) {
            for (value in listOf(-1, 1.5, true, "2", JSONObject(), org.json.JSONArray())) {
                unreadable(body().put(field, value).toString())
            }
            if (field != "until") {
                unreadable(body().put(field, JSONObject.NULL).toString())
            }
        }
        for (field in listOf("month", "pack")) {
            for (value in listOf(-1, 1.5, true, "2", JSONObject.NULL)) {
                unreadable(body().apply { getJSONObject("sizes").put(field, value) }.toString())
            }
        }
        assertEquals(1L, paid(body().put("month", 1.0).toString()).month)
        unreadable(body().toString().replace("\"month\":63", "\"month\":1.0000000000000000001"))
        unreadable(body().toString().replace("\"pack\":40", "\"pack\":9223372036854775808"))
    }

    @Test
    fun onlyJsonCanDescribeTheStanding() {
        for (text in listOf("{free:true}", "{'free':true}", "{\"free\":true,}", "{\"free\":true} trailing", "[]", "null")) {
            unreadable(text)
        }
    }

    @Test
    fun thePayNoteUsesTheContractWords() {
        assertEquals("From your record. You have no asks left. See Settings.", Notes.words("line", "server: pay", true))
        assertEquals("No answer. You have no asks left. See Settings.", Notes.words("talk", "server: pay", true))
    }
}
