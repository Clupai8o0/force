package com.clupai.force.engine

import java.io.File
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class KeysTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val folder get() = File(temp.root, "keys")

    private open class Reverse : Locker {
        override fun lock(plain: ByteArray): ByteArray? = plain.reversedArray()
        override fun open(locked: ByteArray): ByteArray? = locked.reversedArray()
    }

    @Test
    fun savesOnlyLockedBytesAndReplacesOrRemovesOneKeyAtATime() {
        val keys = Keys(folder, Reverse())
        assertFalse(keys.has("claude"))
        assertNull(keys.read("claude"))
        assertFalse(keys.save("claude", " \r\n"))
        assertFalse(keys.has("claude"))
        assertTrue(keys.save("claude", "  first \r\n"))
        assertTrue(keys.has("claude"))
        assertEquals("tsrif", File(folder, "claude").readText())
        assertEquals("first", keys.read("claude"))
        assertTrue(keys.save("gpt", "another"))
        assertTrue(keys.save("claude", "second"))
        assertFalse(keys.save("claude", ""))
        assertEquals("second", keys.read("claude"))
        keys.remove("claude")
        assertFalse(keys.has("claude"))
        assertNull(keys.read("claude"))
        assertEquals("another", keys.read("gpt"))
    }

    @Test
    fun onlyAPermanentFailureRemovesTheFile() {
        val original = Keys(folder, Reverse())
        assertTrue(original.save("claude", "first"))
        val busy = Keys(folder, object : Reverse() {
            override fun open(locked: ByteArray): ByteArray? = throw IOException()
        })
        assertNull(busy.read("claude"))
        assertEquals("first", original.read("claude"))
        val lost = Keys(folder, object : Reverse() {
            override fun open(locked: ByteArray): ByteArray? = null
        })
        assertTrue(lost.has("claude"))
        assertNull(lost.read("claude"))
        assertFalse(original.has("claude"))
    }

    @Test
    fun failedLockLeavesTheOldKeyAlone() {
        val original = Keys(folder, Reverse())
        assertTrue(original.save("gpt", "first"))
        val failed = Keys(folder, object : Reverse() {
            override fun lock(plain: ByteArray): ByteArray? = null
        })
        assertFalse(failed.save("claude", "new"))
        assertFalse(failed.save("gpt", "new"))
        assertEquals("first", original.read("gpt"))
        assertEquals(listOf("gpt"), folder.list()?.toList())
    }

    @Test
    fun failedMoveLeavesNoTemporaryFile() {
        val keys = Keys(folder, Reverse())
        val target = File(folder, "gpt")
        assertTrue(target.mkdirs())
        assertFalse(keys.save("gpt", "new"))
        assertTrue(target.isDirectory)
        assertEquals(listOf("gpt"), folder.list()?.toList())
    }
}
