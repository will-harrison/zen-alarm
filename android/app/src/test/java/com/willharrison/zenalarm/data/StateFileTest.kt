package com.willharrison.zenalarm.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** An update must never cost anyone their alarms. */
class StateFileTest {
    @get:Rule val folder = TemporaryFolder()
    private val file by lazy { File(folder.root, "state.json") }
    private val store by lazy { StateFile(file) }
    private fun copies() = folder.root.listFiles()!!.filter { ".unreadable-" in it.name }
    private fun sample(name: String) = javaClass.getResource("/saved-states/$name")!!.readText()

    /** Every file in saved-states was written by an earlier version. All of them must load whole. */
    @Test fun everyEarlierVersionsFileLoadsWhole() {
        val samples = File(javaClass.getResource("/saved-states")!!.toURI()).listFiles()!!
        assertTrue(samples.isNotEmpty())
        for (s in samples) {
            file.writeText(s.readText())
            val state = store.load()
            assertFalse(s.name, store.lost || state.unreadable)
            assertEquals(s.name, 2, state.alarms.size)
            assertEquals(s.name, listOf(10, 0), state.alarms.map { it.snoozeMinutes })
            store.save(state)
            assertEquals(s.name, state, store.load())
        }
        assertTrue(copies().isEmpty())
    }

    @Test fun oneBadEntryDoesNotTakeTheOthersWithIt() {
        val original = sample("0.1.0-before-named-sets.json").replaceFirst("\"mer\":\"AM\"", "\"mer\":\"??\"")
        file.writeText(original)
        val state = store.load()
        assertEquals(listOf("6f1d3a53-0b0e-4c58-9c0c-2b1e6e1b7a03"), state.alarms.map { it.id.toString() })
        assertEquals(1, state.timers.size)
        assertTrue(store.lost && state.unreadable)
        assertEquals(original, copies().single().readText())
        // Said until dismissed, but not a new loss at the next start.
        assertTrue(store.load().unreadable)
        assertFalse(store.lost)
        assertEquals(1, copies().size)
    }

    @Test fun aFileThatIsNotReadableAtAllIsKept() {
        for (junk in listOf("", "{\"alarms\":[", "[]", "{\"alarms\":\"none\"}")) {
            folder.root.listFiles()!!.forEach { it.delete() }
            file.writeText(junk)
            val state = store.load()
            assertTrue(junk, store.lost && state.unreadable && state.alarms.isEmpty())
            store.save(AppState())
            assertEquals(junk, copies().single().readText())
        }
    }

    @Test fun firstLaunchHasNothingToSay() {
        val state = store.load()
        assertFalse(store.lost || state.unreadable)
        assertTrue(copies().isEmpty())
    }
}
