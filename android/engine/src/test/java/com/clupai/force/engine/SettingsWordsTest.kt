package com.clupai.force.engine

import java.io.File
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsWordsTest {
    private val root: File = generateSequence(File(requireNotNull(System.getProperty("user.dir"))).absoluteFile) { it.parentFile }
        .first { File(it, "spec/SCREENS.md").isFile }
    private val contract = File(root, "spec/SCREENS.md").readText().replace(Regex("\\s+"), " ")
    private val strings = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        .parse(File(root, "android/engine/src/main/res/values/strings.xml")).getElementsByTagName("string")

    private fun words(name: String, vararg values: Any): String {
        val node = (0 until strings.length).map { strings.item(it) }
            .first { it.attributes.getNamedItem("name").nodeValue == name }
        return String.format(Locale.ENGLISH, node.textContent.replace("\\'", "'"), *values)
    }

    @Test
    fun signInExplainsBuyingAndKeepingAsksInTheContractWords() {
        for (name in listOf("sign_in_help", "sign_in_sent", "sign_in_where", "sign_in_kept", "sign_in_stopping")) {
            assertTrue(name, contract.contains(words(name)))
        }
    }

    @Test
    fun asksAndDeletionUseOnlyTheContractWords() {
        for (name in listOf("asks", "no_asks", "asks_help", "asks_iphone", "try_again", "delete_account_help", "delete_month", "delete_asks_unknown")) {
            assertTrue(name, contract.contains(words(name)))
        }
        assertTrue(contract.contains(words("month_asks", 63L, "27 January")))
        assertTrue(contract.contains(words("pack_asks", 40L)))
        assertTrue(contract.contains(words("delete_pack", 40L)))
        assertTrue(contract.contains(words("delete_pack_one", 1L)))
    }

    @Test
    fun oneAskHasTheSingularFormInEachPlace() {
        assertEquals("1 ask left until 27 January.", words("month_ask_one", 1L, "27 January"))
        assertEquals("1 ask left from packs.", words("pack_ask_one", 1L))
        assertEquals("The 1 ask left from packs is lost.", words("delete_pack_one", 1L))
    }
}
