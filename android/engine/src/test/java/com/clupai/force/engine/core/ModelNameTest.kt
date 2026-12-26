package com.clupai.force.engine.core

import org.junit.Assert.assertEquals
import org.junit.Test

class ModelNameTest {
    @Test
    fun keepsOnlyTheAllowedCharacters() {
        assertEquals("AZaz09._:/-", ModelName.clean("AZaz09._:/- é☃\t"))
        assertEquals("claude-opus-5-5", ModelName.clean(" claude-opus-5-5 "))
        assertEquals("", ModelName.clean(""))
    }

    @Test
    fun countsOnlyTheCharactersItKeeps() {
        val letters = "abcdefg".repeat(10)
        assertEquals(letters.take(64), ModelName.clean("  $letters"))
    }
}
