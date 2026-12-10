package com.runmast.quotle

import com.runmast.quotle.engine.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.ZoneId

/**
 * The app must give the same quote as gameshelf.co/quotle on every day. parity-fixture.json was made by running the
 * website's own functions (quotle/ios/tools/gen-quotes.mjs) in two time zones, with quotle.info's feed and without it.
 * This compares every day from launch to mid-2032, in both zones, both ways. The iPhone app runs the same fixture.
 */
class PuzzleParityTest {
    private val data = File(System.getProperty("quotle.data")!!).inputStream().use(DataFile::load)

    @Test fun everyDayMatchesTheWebsite() {
        val fixture = Json.parseToJsonElement(File(System.getProperty("quotle.fixture")!!).readText()).jsonObject
        val withFeed = Library.of(data)
        val noFeed = Library(data.builtIn, null)
        assertEquals("the bundled feed is the one the fixture was made with", fixture["feedFrom"]!!.jsonPrimitive.content, data.feed?.from)
        assertEquals(fixture["feedDays"]!!.jsonPrimitive.int, data.feed?.days?.size)
        val zones = fixture["zones"]!!.jsonObject
        assertEquals(2, zones.size)
        var checked = 0
        val mismatches = mutableListOf<String>()
        for ((zone, rows) in zones) {
            val z = ZoneId.of(zone)
            assertTrue(rows.jsonArray.size > 2000)
            for (r in rows.jsonArray) {
                val row = r.jsonArray
                val day = DayKey.parse(row[0].jsonPrimitive.content)!!
                val a = withFeed.quoteFor(day, z).number
                val b = noFeed.quoteFor(day, z).number
                if (a != row[1].jsonPrimitive.int) mismatches += "$zone $day with feed: #$a vs website #${row[1]}"
                if (b != row[2].jsonPrimitive.int) mismatches += "$zone $day no feed: #$b vs website #${row[2]}"
                checked += 2
            }
        }
        assertTrue("${mismatches.size} of $checked days differ from the website, first: ${mismatches.take(5)}", mismatches.isEmpty())
    }

    @Test fun knownDays() {
        val lib = Library.of(data)
        val ny = ZoneId.of("America/New_York")
        assertEquals("Emily Dickinson", lib.quoteFor(DayKey(2026, 3, 1), ny).name)
        assertEquals(382, lib.quoteFor(DayKey(2026, 10, 11), ny).number)
        assertEquals(467, lib.quoteFor(DayKey(2026, 10, 12), ny).number)
        assertEquals(625, lib.quoteFor(DayKey(2026, 12, 9), ny).number)
        assertEquals(310, data.builtIn.size)
        assertTrue(lib.authors.size > 300)
    }

    @Test fun onePersonOneName() {
        val lib = Library.of(data)
        val byKey = lib.authors.groupBy(Library::personKey).filterValues { it.size > 1 }
        assertTrue("people listed under two spellings: $byKey", byKey.isEmpty())
    }
}
