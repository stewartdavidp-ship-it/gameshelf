package com.runmast.gameshelf

import android.Manifest
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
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
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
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
     * Paste button does nothing, so the tap test can prove it catches a broken control), gsPaste=<text> (what Paste reads),
     * gsNarrow=507 (draw the app in a column that many dp wide, as split screen at half a tablet does: the emulator can't
     * split its screen from a test).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private var debugPaste: String? = null

    /**
     * Phones stay upright; tablets (smallest width 600dp and up) turn every way and fill the screen. Decided at runtime,
     * not in the manifest, so a foldable switches as it opens and closes (Slate's MainActivity). Android 16 honours this for
     * a game (appCategory="game").
     */
    private fun pickOrientation(config: Configuration = resources.configuration) {
        val want = if (config.smallestScreenWidthDp >= 600) ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                   else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        if (requestedOrientation != want) requestedOrientation = want
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        pickOrientation(newConfig)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        pickOrientation()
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
        val narrow = if (BuildConfig.DEBUG) intent.getStringExtra("gsNarrow")?.toIntOrNull() ?: 0 else 0
        setContent { ShelfTheme {
            Box(Modifier.fillMaxSize().background(if (narrow > 0) Color.Black else Palette.ink), contentAlignment = Alignment.Center) {
                BoxWithConstraints(if (narrow > 0) Modifier.width(narrow.dp).fillMaxHeight() else Modifier.fillMaxSize()) {
                    CompositionLocalProvider(LocalLayout provides HubLayout(maxWidth)) { App(version.versionName ?: "?", version.longVersionCode.toString()) }
                }
            }
        } }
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

    private val nav = HubNav()
    /** What a key means on the screen in front, set as it's drawn. */
    private var onKey: (HubKey) -> Unit = {}
    /** Keys taken here, so letting go of one doesn't reach the screen either. */
    private val held = mutableSetOf<Int>()

    /**
     * A hardware keyboard (a tablet's, mostly), as on the iPad: the arrows move through the list, Enter opens, Escape goes
     * back, Ctrl and 1 to 4 are the tabs. Taken here, before Compose, so the arrows move the choice and not Compose's own
     * focus. Tab stays Compose's: it walks every control, buttons too, and Enter then presses the one it's on. Dialogs and
     * sheets have their own windows, so none of this reaches past one that's open.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_UP && held.remove(event.keyCode)) return true
        if (!::model.isInitialized || event.action != KeyEvent.ACTION_DOWN || !press(event)) return super.dispatchKeyEvent(event)
        held += event.keyCode
        return true
    }

    private fun press(event: KeyEvent): Boolean {
        if (event.isAltPressed || event.isMetaPressed) return false
        if (event.isCtrlPressed) {
            val t = Tab.entries.getOrNull(event.keyCode - KeyEvent.KEYCODE_1) ?: return false
            if (nav.typing) nav.stopTyping += 1
            nav.tab = t
            return true
        }
        val key = when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_UP -> HubKey.Up
            KeyEvent.KEYCODE_DPAD_DOWN -> HubKey.Down
            KeyEvent.KEYCODE_DPAD_LEFT -> HubKey.Left
            KeyEvent.KEYCODE_DPAD_RIGHT -> HubKey.Right
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> HubKey.Enter
            KeyEvent.KEYCODE_ESCAPE -> HubKey.Escape
            KeyEvent.KEYCODE_TAB -> { nav.tabbing = true; return false }
            else -> return false
        }
        if (nav.typing) {
            // In the search box, Down, Enter and Escape go back to the list; everything else is typing.
            if (key != HubKey.Down && key != HubKey.Enter && key != HubKey.Escape) return false
            nav.stopTyping += 1
            nav.tabbing = false
            if (key == HubKey.Down) onKey(key)
            return true
        }
        if (key == HubKey.Enter && nav.tabbing) return false
        nav.tabbing = false
        onKey(key)
        return true
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun App(version: String, build: String) {
        val settings = model.settings
        val scope = rememberCoroutineScope()
        val layout = LocalLayout.current
        val two = layout.twoPanes
        val search = rememberSaveable(saver = CatalogSearch.Saver) { CatalogSearch() }
        var reminderOn by remember { mutableStateOf(settings.reminderOn) }
        var hapticsOn by remember { mutableStateOf(settings.hapticsOn) }
        var pickTime by remember { mutableStateOf(false) }
        var confirmReset by remember { mutableStateOf(false) }
        val scrolls = Tab.entries.associateWith { rememberScrollState() }
        val discoverList = rememberLazyListState()
        val tab = nav.tab
        // The list's rows, for the arrow keys, and what the right pane shows until something is chosen.
        val items: List<HubPage> = when (tab) {
            Tab.Today -> model.shelf.map { HubPage.Game(it) }
            Tab.History -> historyGames(model).map { HubPage.Game(it) }
            Tab.Discover -> search.shown(model).map { HubPage.Catalog(it.id) }
            Tab.More -> listOf(HubPage.EditShelf, HubPage.About)
        }
        val fallback = if (tab == Tab.History) HubPage.Day(lastPlayed(model)) else items.firstOrNull()
        val chosen = nav.marked(fallback, two)
        /** The page over the list, on one pane. */
        val over = if (two) null else nav.picks[tab]
        SideEffect { onKey = { key -> nav.press(key, items, fallback, two, model.today)?.let(model::open) } }
        fun push(p: HubPage) = nav.choose(p)
        fun pop() = nav.choose(null)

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
            if (t == tab && over == null) scope.launch {   // tapping the tab you're on goes back to its top
                if (t == Tab.Discover) discoverList.animateScrollToItem(0) else scrolls.getValue(t).animateScrollTo(0)
            }
            nav.tab = t
            if (!two) nav.clear()
        }

        BackHandler(enabled = over != null || tab != Tab.Today) { if (over != null) pop() else nav.tab = Tab.Today }

        // Holds the focus when no box or button has it. Without it, Android spends the first key after a touch on choosing
        // something to focus, and that key never reaches the list (Quotle's finding).
        val keys = remember { FocusRequester() }
        var held by remember { mutableStateOf(false) }
        LaunchedEffect(held) { if (!held) runCatching { keys.requestFocus() } }

        Box(Modifier.fillMaxSize().focusRequester(keys).onFocusChanged { held = it.hasFocus }.focusTarget()) {
            Scaffold(containerColor = Palette.ink, bottomBar = {
                if (!layout.wide) NavigationBar(containerColor = Palette.card) {
                    for (t in Tab.entries) NavigationBarItem(t == tab, { select(t) }, icon = { Text(t.icon, fontSize = 18.sp) },
                        label = { Text(t.label) }, modifier = Modifier.testTag("tab-${t.name.lowercase()}"))
                }
            }) { pad ->
                Row(Modifier.fillMaxSize().padding(pad).consumeWindowInsets(pad).statusBarsPadding()) {
                    if (layout.wide) NavigationRail(containerColor = Palette.card) {
                        Spacer(Modifier.height(12.dp))
                        for (t in Tab.entries) NavigationRailItem(t == tab, { select(t) }, icon = { Text(t.icon, fontSize = 18.sp) },
                            label = { Text(t.label) }, modifier = Modifier.testTag("tab-${t.name.lowercase()}").padding(vertical = 4.dp))
                    }
                    val saved = rememberSaveableStateHolder()
                    // The list is drawn from the same place at every width, so a turn or a resize keeps where it's scrolled.
                    if (over == null || over.isSheet) Box(if (two) Modifier.width(layout.listWidth) else Modifier.weight(1f)) {
                        saved.SaveableStateProvider(tab.name) {
                            CompositionLocalProvider(LocalChosen provides chosen) { when (tab) {
                                Tab.Today -> TodayScreen(model, nav, scrolls.getValue(Tab.Today), onGame = { push(HubPage.Game(it)) },
                                    onShare = { shareDay(model.today) },
                                    onPaste = { if (BuildConfig.DEBUG && DebugSwitches.broken == "paste") Unit else model.paste(clipboardText()) },
                                    onReminder = ::setReminder, goDiscover = { nav.tab = Tab.Discover })
                                Tab.History -> HistoryScreen(model, nav, scrolls.getValue(Tab.History), onGame = { push(HubPage.Game(it)) },
                                    onDay = { push(HubPage.Day(it)) })
                                Tab.Discover -> DiscoverScreen(model, nav, search, discoverList, onDetail = { push(HubPage.Catalog(it.id)) })
                                Tab.More -> MoreScreen(model, scrolls.getValue(Tab.More), reminderOn, hapticsOn,
                                    onShelf = { push(HubPage.EditShelf) }, onReminder = ::setReminder, onTime = { pickTime = true },
                                    onHaptics = { hapticsOn = it; settings.hapticsOn = it; model.haptics.select() },
                                    onLeaderboards = { leaderboards() }, onFeedback = { feedback(version, build) },
                                    onAbout = { push(HubPage.About) }, onReset = { confirmReset = true })
                            } }
                        }
                    }
                    if (two) VerticalDivider(color = Palette.line)
                    val page = if (two) chosen else over?.takeUnless { it.isSheet }
                    // A new page is built from scratch. Without the key, Compose reuses the last page's pieces when one game (or day)
                    // follows another, and the screen kept showing the old one while the list marked the new one.
                    if (page != null) key(tab, page) {
                        Box(Modifier.weight(1f)) {
                            saved.SaveableStateProvider("$tab $page") {
                                when (page) {
                                    is HubPage.Game -> GameDetailScreen(model, page.id, ::pop, onShareText = { shareText(it) },
                                        // Beside the list, stay on this game when taking it off changes what's first in the list.
                                        onShelfChange = { if (two) push(page) })
                                    HubPage.EditShelf -> EditShelfScreen(model, ::pop, goDiscover = { pop(); nav.tab = Tab.Discover })
                                    HubPage.About -> AboutScreen(model, version, build, ::pop)
                                    is HubPage.Day -> DayPane(model, page.day, onShare = { shareDay(page.day) })
                                    is HubPage.Catalog -> model.catalog.firstOrNull { it.id == page.id }?.let { g ->
                                        CatalogPane(model, g, onDetail = { push(HubPage.Catalog(it.id)) })
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Toast(model.toast, { model.toast = null }, Modifier.align(Alignment.BottomCenter).padding(bottom = if (layout.wide) 40.dp else 96.dp))
        }

        if (over is HubPage.Day) DaySheet(model, over.day, onShare = { shareDay(over.day) }, onClose = ::pop)
        if (over is HubPage.Catalog) model.catalog.firstOrNull { it.id == over.id }?.let { g -> CatalogSheet(model, g, onClose = ::pop) }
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
