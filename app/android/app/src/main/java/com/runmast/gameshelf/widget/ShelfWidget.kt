package com.runmast.gameshelf.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.*
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.runmast.gameshelf.MainActivity
import com.runmast.gameshelf.data.*

/**
 * The home-screen widget: today's shelf, what's played (a check) and what's left, the goal and the streak. It reads what Game
 * Shelf last read from the games; Game Shelf updates it whenever anything changes, and Android every 30 minutes.
 */
class ShelfWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val settings = ShelfSettings(context)
        val history = ShelfHistory.load(context)
        val catalog = CatalogSource.offline(context)
        val today = DayKey.today()
        val shelf = settings.shelf.map { id ->
            Original.find(id)?.let { id to it.icon } ?: (id to (catalog.firstOrNull { it.id == id }?.icon ?: "🎲"))
        }
        val played = history.gamesPlayed(today)
        val done = settings.shelf.count { it in played }
        val goal = settings.goalCount(settings.shelf.size)
        val streak = history.shelfStreak(today)
        provideContent { Content(shelf, played, done, goal, streak) }
    }

    @Composable
    private fun Content(shelf: List<Pair<String, String>>, played: Set<String>, done: Int, goal: Int, streak: Int) {
        val white = ColorProvider(Color(0xFFF2F2F7)); val muted = ColorProvider(Color(0xFF9A9AB0))
        Column(GlanceModifier.fillMaxSize().background(Color(0xFF12121A)).cornerRadius(20.dp).padding(14.dp)
            .clickable(actionStartActivity<MainActivity>())) {
            Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("📚 Today", style = TextStyle(color = white, fontSize = 16.sp, fontWeight = FontWeight.Bold))
                Spacer(GlanceModifier.defaultWeight())
                Text("$done/$goal", style = TextStyle(color = if (done >= goal && goal > 0) ColorProvider(Color(0xFF48BB78)) else ColorProvider(Color(0xFF8B9BFF)),
                    fontSize = 16.sp, fontWeight = FontWeight.Bold))
            }
            Spacer(GlanceModifier.height(8.dp))
            Row(GlanceModifier.fillMaxWidth()) {
                for ((id, icon) in shelf.take(8)) {
                    val on = id in played
                    Box(GlanceModifier.size(34.dp).background(if (on) Color(0xFF2E7D4F) else Color(0xFF1E1E2A)).cornerRadius(9.dp),
                        contentAlignment = Alignment.Center) { Text(if (on) "✓" else icon, style = TextStyle(color = white, fontSize = 15.sp)) }
                    Spacer(GlanceModifier.width(4.dp))
                }
            }
            Spacer(GlanceModifier.height(8.dp))
            Text(when { shelf.isEmpty() -> "Add games in Game Shelf"; done >= goal -> "Shelf done for today"; else -> "${maxOf(0, shelf.size - played.count { p -> shelf.any { it.first == p } })} left to play" } +
                if (streak > 0) " · 🔥 $streak" else "", style = TextStyle(color = muted, fontSize = 13.sp))
        }
    }
}

class ShelfWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ShelfWidget()
}
