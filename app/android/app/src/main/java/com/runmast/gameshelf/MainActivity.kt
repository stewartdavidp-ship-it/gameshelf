package com.runmast.gameshelf

import android.Manifest
import android.content.ClipboardManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import com.runmast.gameshelf.data.*
import com.runmast.gameshelf.services.Haptics
import com.runmast.gameshelf.services.PlayGames
import com.runmast.gameshelf.services.Reminders
import com.runmast.gameshelf.ui.*
import kotlinx.coroutines.launch
import java.io.File
import java.time.format.DateTimeFormatter
import java.util.Locale

class MainActivity : ComponentActivity() {
    private lateinit var model: HubModel

    /**
     * Debug builds only (release builds ignore them), for the tap test and screenshots, like the iPhone app's launch switches:
     * gsReset (start fresh), gsFixtures (made-up results from the five games), gsDay=2026-12-09 (pretend today is that day),
     * gsNoGames (no Play Games), gsNoOpen (Play shows what it would open), gsOffline (no live catalog), gsBreak=paste (the
     * Paste button does nothing, so the tap test can prove it catches a broken control), gsPaste=<text> (what Paste reads).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private var debugPaste: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val settings = ShelfSettings(this)
        if (BuildConfig.DEBUG) {
            DayKey.fixedToday = DayKey.parse(intent.getStringExtra("gsDay"))
            if (flag("gsReset") && savedInstanceState == null) { settings.reset(); Folders.root(this).deleteRecursively() }
            if (flag("gsFixtures") && savedInstanceState == null) DebugFixtures.write(Folders.results(this), DayKey.today())
            DebugSwitches.noOpen = flag("gsNoOpen"); DebugSwitches.offline = flag("gsOffline")
            DebugSwitches.broken = intent.getStringExtra("gsBreak"); debugPaste = intent.getStringExtra("gsPaste")
        }
        model = HubModel(this, settings, Haptics(this) { settings.hapticsOn }, PlayGames(this, flag("gsNoGames")), lifecycleScope)
        model.loadCatalog()
        val version = packageManager.getPackageInfo(packageName, 0)
        setContent { ShelfTheme { App(version.versionName ?: "?", version.longVersionCode.toString()) } }
        if (savedInstanceState == null) receive(intent)
    }

    override fun onResume() {
        super.onResume()
        if (::model.isInitialized) model.refresh()
    }

    override fun onStop() {
        super.onStop()
        if (::model.isInitialized) model.endVisit()
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::model.isInitialized) model.close()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
    }

    /** A result shared to Game Shelf from a game (Android's share sheet): logged like a paste. */
    private fun receive(i: Intent?) {
        if (i?.action == Intent.ACTION_SEND && i.type?.startsWith("text/") == true) model.paste(i.getStringExtra(Intent.EXTRA_TEXT))
    }

    private fun clipboardText(): String? {
        debugPaste?.let { return it }
        val cm = getSystemService(ClipboardManager::class.java)
        return cm.primaryClip?.takeIf { it.itemCount > 0 }?.let { clip -> (0 until clip.itemCount).joinToString("\n") { clip.getItemAt(it).coerceToText(this).toString() } }
    }

    private enum class Tab(val label: String, val icon: String) { Today("Today", "☀"), History("History", "▦"), Discover("Discover", "✦"), More("More", "⋯") }

    private sealed interface Page {
        data class Game(val id: String) : Page
        data object EditShelf : Page
        data object About : Page
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun App(version: String, build: String) {
        val settings = model.settings
        val scope = rememberCoroutineScope()
        var tab by remember { mutableStateOf(Tab.Today) }
        var stack by remember { mutableStateOf(listOf<Page>()) }
        var day by remember { mutableStateOf<DayKey?>(null) }
        var catalogGame by remember { mutableStateOf<CatalogGame?>(null) }
        var reminderOn by remember { mutableStateOf(settings.reminderOn) }
        var hapticsOn by remember { mutableStateOf(settings.hapticsOn) }
        var pickTime by remember { mutableStateOf(false) }
        var confirmReset by remember { mutableStateOf(false) }
        val scrolls = Tab.entries.associateWith { rememberScrollState() }
        val discoverList = rememberLazyListState()
        fun push(p: Page) { stack = stack + p }
        fun pop() { stack = stack.dropLast(1) }

        val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            settings.reminderOn = granted; reminderOn = granted
            Reminders.reschedule(this, settings, model.shelfDone)
            if (!granted) model.toast = "Notifications are off for Game Shelf. Turn them on in Settings to get the reminder."
        }
        fun setReminder(on: Boolean) {
            settings.reminderAsked = true; model.askReminder = false
            if (on && !Reminders.canNotify(this) && Build.VERSION.SDK_INT >= 33) { askPermission.launch(Manifest.permission.POST_NOTIFICATIONS); return }
            settings.reminderOn = on; reminderOn = on
            Reminders.reschedule(this, settings, model.shelfDone)
        }
        fun leaderboards() = scope.launch {
            if (!model.playGames.showLeaderboards()) model.toast =
                if (model.playGames.configured) "Couldn't open Google Play Games." else "Leaderboards are coming soon on Android."
        }
        fun select(t: Tab) {
            model.haptics.select()
            if (t == tab && stack.isEmpty()) scope.launch {   // tapping the tab you're on goes back to its top
                if (t == Tab.Discover) discoverList.animateScrollToItem(0) else scrolls.getValue(t).animateScrollTo(0)
            }
            tab = t; stack = emptyList()
        }

        BackHandler(enabled = stack.isNotEmpty() || tab != Tab.Today) { if (stack.isNotEmpty()) pop() else tab = Tab.Today }

        Box(Modifier.fillMaxSize()) {
            Scaffold(containerColor = Palette.ink, bottomBar = {
                NavigationBar(containerColor = Palette.card) {
                    for (t in Tab.entries) NavigationBarItem(t == tab, { select(t) }, icon = { Text(t.icon, fontSize = 18.sp) },
                        label = { Text(t.label) }, modifier = Modifier.testTag("tab-${t.name.lowercase()}"))
                }
            }) { pad ->
                Box(Modifier.fillMaxSize().padding(pad).consumeWindowInsets(pad).statusBarsPadding()) {
                    val saved = rememberSaveableStateHolder()
                    val top = stack.lastOrNull()
                    saved.SaveableStateProvider(top?.toString() ?: tab.name) {
                        when (top) {
                            is Page.Game -> GameDetailScreen(model, top.id, ::pop, onShareText = { shareText(it) })
                            Page.EditShelf -> EditShelfScreen(model, ::pop, goDiscover = { stack = emptyList(); tab = Tab.Discover })
                            Page.About -> AboutScreen(model, version, build, ::pop)
                            null -> when (tab) {
                                Tab.Today -> TodayScreen(model, scrolls.getValue(Tab.Today), onGame = { push(Page.Game(it)) },
                                    onShare = { shareDay(model.today) },
                                    onPaste = { if (BuildConfig.DEBUG && DebugSwitches.broken == "paste") Unit else model.paste(clipboardText()) },
                                    onReminder = ::setReminder, goDiscover = { tab = Tab.Discover })
                                Tab.History -> HistoryScreen(model, scrolls.getValue(Tab.History), onGame = { push(Page.Game(it)) }, onDay = { day = it })
                                Tab.Discover -> DiscoverScreen(model, discoverList, onDetail = { catalogGame = it })
                                Tab.More -> MoreScreen(model, scrolls.getValue(Tab.More), reminderOn, hapticsOn,
                                    onShelf = { push(Page.EditShelf) }, onReminder = ::setReminder, onTime = { pickTime = true },
                                    onHaptics = { hapticsOn = it; settings.hapticsOn = it; model.haptics.select() },
                                    onLeaderboards = { leaderboards() }, onFeedback = { feedback(version, build) },
                                    onAbout = { push(Page.About) }, onReset = { confirmReset = true })
                            }
                        }
                    }
                }
            }
            Toast(model.toast, { model.toast = null }, Modifier.align(Alignment.BottomCenter).padding(bottom = 96.dp))
        }

        day?.let { d -> DaySheet(model, d, onShare = { shareDay(d) }, onClose = { day = null }) }
        catalogGame?.let { g -> CatalogSheet(model, g, onClose = { catalogGame = null }) }
        if (pickTime) {
            val state = rememberTimePickerState(settings.reminderHour, settings.reminderMinute, is24Hour = false)
            AlertDialog(onDismissRequest = { pickTime = false }, modifier = Modifier.testTag("time-picker"),
                text = { TimePicker(state) },
                confirmButton = { TextButton(onClick = {
                    settings.reminderHour = state.hour; settings.reminderMinute = state.minute; pickTime = false
                    Reminders.reschedule(this, settings, model.shelfDone)
                }, modifier = Modifier.testTag("time-ok")) { Text("OK") } },
                dismissButton = { TextButton(onClick = { pickTime = false }, modifier = Modifier.testTag("time-cancel")) { Text("Cancel") } })
        }
        if (confirmReset) AlertDialog(onDismissRequest = { confirmReset = false }, modifier = Modifier.testTag("reset-dialog"),
            title = { Text("Reset Game Shelf?") },
            text = { Text("Pasted results and your shelf go back to the start. Results the game apps saved stay.") },
            confirmButton = { TextButton({ confirmReset = false; model.reset(); reminderOn = false }, Modifier.testTag("reset-confirm")) {
                Text("Reset", color = Palette.bad) } },
            dismissButton = { TextButton({ confirmReset = false }, Modifier.testTag("reset-cancel")) { Text("Cancel") } })
        model.nameCard?.let { name ->
            AlertDialog(onDismissRequest = {}, modifier = Modifier.testTag("name-card"),
                title = { Text("Your name on the leaderboards") },
                text = { Text("On Game Shelf's leaderboards you'll appear as $name.") },
                confirmButton = { TextButton({ settings.nameAsked = true; model.nameCard = null }, Modifier.testTag("name-keep")) { Text("Keep it") } },
                dismissButton = { TextButton({ settings.nameAsked = true; model.nameCard = null; model.playGames.openProfile() },
                    Modifier.testTag("name-change")) { Text("Change name") } })
        }
    }

    private fun feedback(version: String, build: String) {
        val subject = Uri.encode("Game Shelf for Android $version ($build)")
        runCatching { startActivity(Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:support@gameshelf.co?subject=$subject"))) }
            .onFailure { model.toast = "Write to support@gameshelf.co" }
    }

    private fun shareText(text: String) {
        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, text) }, "Share"))
    }

    /** Android's share sheet: the day as text, in the website's shape, and a picture of the shelf that day. */
    private fun shareDay(day: DayKey) {
        val text = model.shareText(day)
        val uri = runCatching {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val f = File(dir, "gameshelf-$day.png")
            f.outputStream().use { dayCard(day).compress(Bitmap.CompressFormat.PNG, 100, it) }
            FileProvider.getUriForFile(this, "$packageName.share", f)
        }.getOrNull()
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_TEXT, text)
            if (uri != null) { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) } else type = "text/plain"
        }
        startActivity(Intent.createChooser(send, "Share my day"))
    }

    /** The picture shared with a day: the title, each game's result and grid, the streak. */
    private fun dayCard(day: DayKey): Bitmap {
        val rows = model.dayRows(day)
        val w = 1080
        val h = 330 + rows.sumOf { (_, r) -> 110 + (r.shortGrid?.lines()?.size ?: 0) * 46 } + 120
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), 0xFF1A1C45.toInt(), 0xFF0A0A0F.toInt(), Shader.TileMode.CLAMP) })
        val bold = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt(); typeface = bold; textSize = 64f }
        c.drawText("📚 Game Shelf", 60f, 130f, p)
        p.textSize = 40f; p.color = 0xFF9A9AB0.toInt(); p.textAlign = Paint.Align.RIGHT
        c.drawText(day.date.format(DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US)), w - 60f, 125f, p)
        p.textAlign = Paint.Align.LEFT
        var y = 250f
        val box = Paint(Paint.ANTI_ALIAS_FLAG)
        for ((g, r) in rows) {
            box.color = android.graphics.Color.argb(255, (g.color.red * 255).toInt(), (g.color.green * 255).toInt(), (g.color.blue * 255).toInt())
            c.drawRoundRect(RectF(60f, y - 58f, 150f, y + 32f), 24f, 24f, box)
            p.textSize = 48f; p.color = 0xFFFFFFFF.toInt(); p.textAlign = Paint.Align.CENTER
            c.drawText(g.icon, 105f, y + 4f, p); p.textAlign = Paint.Align.LEFT
            p.textSize = 44f; c.drawText(g.name + (r.mode?.let { " (${it.removeSuffix(" daily")})" } ?: ""), 180f, y, p)
            val nameW = p.measureText(g.name + (r.mode?.let { " (${it.removeSuffix(" daily")})" } ?: "") + "   ")
            p.textSize = 40f; p.color = if (r.won) 0xFF48BB78.toInt() else 0xFFF56565.toInt()
            c.drawText(if (r.won) r.summary else "✗ ${r.summary}", 180f + nameW, y, p)
            y += 60f
            r.shortGrid?.lines()?.forEach { line -> p.textSize = 34f; p.color = 0xFFFFFFFF.toInt(); c.drawText(line, 180f, y, p); y += 46f }
            y += 50f
        }
        val streak = model.history.shelfStreak(day)
        p.textSize = 42f
        if (streak > 1) { p.color = 0xFFFFA500.toInt(); c.drawText("🔥 $streak days in a row", 60f, h - 60f, p) }
        p.color = 0xFF9A9AB0.toInt(); p.textAlign = Paint.Align.RIGHT; c.drawText("gameshelf.co", w - 60f, h - 60f, p)
        return b
    }
}
