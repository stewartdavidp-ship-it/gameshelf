package com.runmast.gameshelf.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
fun MoreScreen(model: HubModel, scroll: androidx.compose.foundation.ScrollState, reminderOn: Boolean, hapticsOn: Boolean,
               onShelf: () -> Unit, onReminder: (Boolean) -> Unit, onTime: () -> Unit, onHaptics: (Boolean) -> Unit,
               onLeaderboards: () -> Unit, onFeedback: () -> Unit, onAbout: () -> Unit, onReset: () -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(scroll).reading(LocalLayout.current.listMax).padding(horizontal = 16.dp).padding(bottom = 24.dp).testTag("more")) {
        BigTitle("More", Modifier.padding(top = 8.dp, bottom = 8.dp))
        Section("Shelf") {
            SettingRow("Your shelf", "${model.shelf.size} games ›", "more-shelf", chosen = LocalChosen.current == HubPage.EditShelf, onClick = onShelf)
            HorizontalDivider(color = Palette.line)
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Daily goal", Modifier.weight(1f))
                TextButton({ model.changeGoal(maxOf(1, model.goalCount - 1)) }, Modifier.testTag("goal-minus").semantics { contentDescription = "Fewer games" },
                    enabled = model.goalCount > 1) { Text("−", fontSize = 20.sp) }
                Text("${model.goalCount} games", Modifier.testTag("goal-value"))
                TextButton({ model.changeGoal(model.goalCount + 1) }, Modifier.testTag("goal-plus").semantics { contentDescription = "More games" },
                    enabled = model.goalCount < maxOf(1, model.shelf.size)) { Text("+", fontSize = 20.sp) }
            }
        }
        Section("Reminder", "Only on days something on your shelf is still unplayed.") {
            Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Evening reminder", Modifier.weight(1f))
                Switch(reminderOn, onReminder, Modifier.testTag("reminder-toggle"))
            }
            if (reminderOn) {
                HorizontalDivider(color = Palette.line)
                SettingRow("Time", LocalTime.of(model.settings.reminderHour, model.settings.reminderMinute)
                    .format(DateTimeFormatter.ofPattern("h:mm a", Locale.US)), "reminder-time", onClick = onTime)
            }
        }
        Section("") {
            if (model.haptics.available) {
                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Vibration", Modifier.weight(1f))
                    Switch(hapticsOn, onHaptics, Modifier.testTag("haptics-toggle"))
                }
                HorizontalDivider(color = Palette.line)
            }
            SettingRow("Leaderboards", null, "more-leaderboards", onClick = onLeaderboards)
        }
        Section("") {
            SettingRow("Send feedback", null, "more-feedback", onClick = onFeedback)
            HorizontalDivider(color = Palette.line)
            SettingRow("About Game Shelf", "›", "more-about", chosen = LocalChosen.current == HubPage.About, onClick = onAbout)
            HorizontalDivider(color = Palette.line)
            SettingRow("Privacy", null, "more-privacy") { model.openLink("https://gameshelf.co/privacy/") }
        }
        Section("", "Clears pasted results and settings. Each game keeps its own results.") {
            SettingRow("Reset Game Shelf", null, "more-reset", Palette.bad, onClick = onReset)
        }
    }
}

@Composable
private fun Section(title: String, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    if (title.isNotEmpty()) Text(title.uppercase(), Modifier.padding(top = 14.dp, bottom = 6.dp, start = 4.dp), fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold, color = Palette.muted)
    else Spacer(Modifier.height(16.dp))
    Column(Modifier.fillMaxWidth().card().padding(vertical = 0.dp), content = content)
    footer?.let { Text(it, Modifier.padding(top = 6.dp, start = 4.dp), fontSize = 12.sp, color = Palette.muted) }
}
