package com.runmast.gameshelf.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import kotlinx.serialization.json.JsonArray
import java.io.File

/**
 * Debug builds only (gsFixtures): made-up results for the last few weeks, in each game's real format, as if the games had
 * answered. Every game most days, a gap 9 days ago, nothing yet today for Rungs. The iPhone app's DebugSetup.writeFixtures.
 */
object DebugFixtures {
    private val json = Json { prettyPrint = true }

    fun write(folder: File, today: DayKey) {
        folder.deleteRecursively(); folder.mkdirs()
        val days = (0 until 24).map { today.adding(-it) }.filter { it != today.adding(-9) }
        fun write(game: String, payloads: List<JsonObject>) {
            val file = JsonObject(mapOf("latest" to payloads.first(), "history" to JsonArray(payloads)))
            File(folder, "$game.json").writeText(json.encodeToString(JsonElement.serializer(), file))
        }
        fun base(id: String, name: String, icon: String, d: DayKey, number: Int?, extra: JsonObject): JsonObject {
            val m = mutableMapOf<String, JsonElement>(
                "gameId" to JsonPrimitive(id), "gameName" to JsonPrimitive(name), "gameIcon" to JsonPrimitive(icon),
                "gameUrl" to JsonPrimitive("https://gameshelf.co/$id/"), "gameVersion" to JsonPrimitive("1.0.0"),
                "source" to JsonPrimitive("android-app"), "timestamp" to JsonPrimitive("${d}T20:15:00Z"),
                "date" to JsonPrimitive(d.toString()), "puzzleId" to JsonPrimitive(d.toString()))
            if (number != null) m["puzzleNumber"] = JsonPrimitive(number)
            m.putAll(extra)
            return JsonObject(m)
        }
        write("slate", days.mapIndexed { i, d ->
            val score = listOf(2, 0, 5, 3, 1, 8, 2)[i % 7]; val won = i % 11 != 4
            base("slate", "Slate", "🪨", d, 142 - i, buildJsonObject {
                putJsonObject("result") { put("won", won); put("score", score); put("hintsUsed", 0); put("gaveUp", false); put("perfect", won && score == 0) }
                putJsonObject("streak") { put("current", 12); put("max", 20) }
                putJsonObject("meta") { put("mode", "easy"); put("consonantCount", score); put("wordsCompleted", if (won) 8 else 6); put("rating", if (won) "🟢" else "💀") }
                put("grid", "⬛🟩🟩⬛🟩\n🟩🟩🟩🟩🟩"); put("scoreLine", if (won) "$score consonants" else "6 of 8")
                put("shareText", "Slate #${142 - i} 🪨 $score")
            })
        })
        write("parity", days.flatMap { d ->
            listOf("easy", "hard").map { level ->
                val n = if (level == "easy") 7 else 9
                base("parity", "Parity", "🔢", d, null, buildJsonObject {
                    putJsonObject("result") { put("won", true); put("score", n); put("attempts", n); put("hintsUsed", 0); put("gaveUp", false); put("perfect", true) }
                    put("streak", 12)
                    putJsonObject("meta") { put("difficulty", n); put("mode", "$level daily") }
                    put("shareText", "Parity $d $level")
                })
            }
        })
        write("rungs", days.drop(1).mapIndexed { i, d ->
            base("rungs", "Rungs", "🪜", d, 300 - i, buildJsonObject {
                put("puzzleId", d.adding(1).toString())   // the UTC date, as Rungs writes it in the evening
                put("gameUrl", "rungs.game")
                putJsonObject("result") { put("won", i % 6 != 2); put("attempts", 3 + i % 3); put("maxAttempts", 6); put("hintsUsed", 0); put("gaveUp", false); put("perfect", false) }
                putJsonObject("streak") { put("current", 0); put("max", 9) }
                putJsonObject("meta") { put("difficulty", "medium"); put("ladderHint", false); put("hint", false); put("stackName", "Kitchen") }
                put("grid", "🟩🟩🟨⬜"); put("scoreLine", "Climbed in ${3 + i % 3}"); put("shareText", "Rungs #${300 - i}")
            })
        })
        write("quotle", days.mapIndexed { i, d ->
            val tries = listOf(2, 3, 3, 1, 4, 2, 5)[i % 7]; val won = i % 9 != 7
            base("quotle", "Quotle", "💬", d, 318 - i, buildJsonObject {
                putJsonObject("result") { put("won", won); put("score", tries); put("attempts", tries); put("maxAttempts", 6); put("hintsUsed", 0); put("gaveUp", !won); put("perfect", won && tries == 1) }
                putJsonObject("streak") { put("current", 7); put("max", 19) }
                putJsonObject("meta") { put("difficulty", 2); put("mode", "daily"); put("category", "Wit") }
                put("grid", "🟥".repeat(tries - 1) + if (won) "🟩" else "🟥"); put("scoreLine", if (won) "$tries/6" else "X/6")
                put("shareText", "Quotle #${318 - i} ${if (won) "$tries" else "X"}/6")
            })
        })
    }
}
