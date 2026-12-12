package com.andy.firefin.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.andy.firefin.core.CoreException
import kotlinx.coroutines.delay
import org.json.JSONObject

// ---------------------------------------------------------------- Live TV (docs/core-commands.md, "Live TV")

private val liveRed = Color(0xFFE5383B)

private fun clock(ms: Long): String =
    java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date(ms))

private fun progressOf(p: JSONObject?, now: Long): Float {
    if (p == null) return 0f
    val s = p.optLong("startMs")
    val e = p.optLong("endMs")
    return if (e > s) ((now - s).toFloat() / (e - s).toFloat()).coerceIn(0f, 1f) else 0f
}

private fun isAiring(p: JSONObject, now: Long): Boolean = p.optLong("startMs") <= now && now < p.optLong("endMs")

/** "Show  ·  Episode title" */
private fun programTitle(p: JSONObject): String =
    listOf(p.optString("name"), p.optString("episodeTitle")).filter { it.isNotBlank() }.joinToString("  ·  ")

/** Starts a channel in the player. */
fun AppModel.playChannel(channelId: String, name: String, accountId: String = liveAccounts.firstOrNull() ?: "") {
    play(Item(JSONObject().put("accountId", accountId).put("id", channelId).put("type", "channel").put("name", name)))
}

/** The small red LIVE tag. */
@Composable
fun LiveBadge() {
    Text("LIVE", color = Color.White, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(liveRed).padding(horizontal = 8.dp, vertical = 2.dp))
}

/** A channel's logo, else its number. */
@Composable
private fun ChannelLogo(channel: JSONObject, width: Dp, height: Dp) {
    val theme = LocalTheme.current
    Box(Modifier.size(width, height).clip(RoundedCornerShape(10.dp)).background(Color.White.copy(alpha = 0.07f)),
        contentAlignment = Alignment.Center) {
        RemoteImage(channel.optString("logo"), contentDescription = channel.optString("name"),
            modifier = Modifier.fillMaxSize().padding(4.dp), contentScale = ContentScale.Fit) {
            Text(channel.optString("number"), color = theme.textDim.toColor(), style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.SemiBold)
        }
    }
}

/** A thin line showing how far through a programme it is. */
@Composable
private fun LiveProgressLine(fraction: Float, modifier: Modifier = Modifier) {
    val theme = LocalTheme.current
    Box(modifier.fillMaxWidth().height(3.dp).clip(RoundedCornerShape(2.dp)).background(Color.White.copy(alpha = 0.14f))) {
        Box(Modifier.fillMaxWidth(fraction).height(3.dp).background(theme.text.toColor()))
    }
}

/** What's on, kept up to date while a Live TV screen shows: read again every 30 seconds, the clock moved on between. */
@Composable
private fun KeepLiveFresh(model: AppModel) {
    LaunchedEffect(Unit) {
        var n = 0
        while (true) {
            if (n++ % 2 == 0) model.refreshLive() else model.liveNowMs = System.currentTimeMillis()
            delay(15_000)
        }
    }
}

/** The Live TV section of the Media tab: the channels, and the guide. */
@Composable
fun LiveTvSection(model: AppModel, bottomRoom: Dp) {
    var view by rememberSaveable { mutableStateOf("channels") }
    KeepLiveFresh(model)
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            MusicChip("Channels", selected = view == "channels", small = true) { view = "channels" }
            MusicChip("Guide", selected = view == "guide", small = true) { view = "guide" }
        }
        if (view == "channels") ChannelList(model, bottomRoom) else LiveGuide(model, bottomRoom)
    }
}

@Composable
private fun ChannelList(model: AppModel, bottomRoom: Dp) {
    val theme = LocalTheme.current
    val now = model.liveNowMs
    if (model.liveChannels.isEmpty()) {
        Text("No channels yet.", color = theme.textDim.toColor(), modifier = Modifier.padding(16.dp))
        return
    }
    LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = bottomRoom),
        verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxSize()) {
        items(model.liveChannels, key = { it.optString("id") }) { channel ->
            val onNow = channel.optJSONObject("now")
            val next = channel.optJSONObject("next")
            Row(Modifier.fillMaxWidth().glassCard(RoundedCornerShape(18.dp), theme.surface.toColor())
                .clickable { model.playChannel(channel.optString("id"), channel.optString("name")) }.padding(10.dp),
                verticalAlignment = Alignment.CenterVertically) {
                ChannelLogo(channel, 84.dp, 52.dp)
                Column(Modifier.weight(1f).padding(start = 12.dp)) {
                    Text(listOf(channel.optString("number"), channel.optString("name")).filter { it.isNotBlank() }.joinToString("  "),
                        color = theme.textDim.toColor(), style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(if (onNow != null) programTitle(onNow) else "Nothing in the guide", color = theme.text.toColor(),
                        style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, maxLines = 1,
                        overflow = TextOverflow.Ellipsis)
                    if (onNow != null) LiveProgressLine(progressOf(onNow, now), Modifier.padding(vertical = 4.dp))
                    if (next != null) Text("Next · " + clock(next.optLong("startMs")) + "  " + next.optString("name"),
                        color = theme.textDim.toColor(), style = MaterialTheme.typography.bodySmall, maxLines = 1,
                        overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/** Media Home's Live TV row: what's on now, channel by channel. */
@Composable
fun LiveNowRow(model: AppModel) {
    val theme = LocalTheme.current
    if (model.liveChannels.isEmpty()) return
    SectionHeader("Live TV")
    LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        items(model.liveChannels, key = { it.optString("id") }) { channel ->
            val onNow = channel.optJSONObject("now")
            Column(Modifier.width(220.dp).glassCard(RoundedCornerShape(18.dp), theme.surface.toColor())
                .clickable { model.playChannel(channel.optString("id"), channel.optString("name")) }.padding(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ChannelLogo(channel, 56.dp, 40.dp)
                    Column(Modifier.weight(1f).padding(start = 10.dp)) {
                        Text(listOf(channel.optString("number"), channel.optString("name")).filter { it.isNotBlank() }.joinToString("  "),
                            color = theme.textDim.toColor(), style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(onNow?.optString("name") ?: "Nothing on", color = theme.text.toColor(),
                            style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, maxLines = 1,
                            overflow = TextOverflow.Ellipsis)
                    }
                }
                LiveProgressLine(progressOf(onNow, model.liveNowMs), Modifier.padding(top = 8.dp))
            }
        }
    }
}

private val guideHour = 220.dp
private val guideLabel = 76.dp
private val guideRow = 64.dp

/** The guide grid: channels down, time across (every row scrolls together), a red line at now. Tap a programme. */
@Composable
private fun LiveGuide(model: AppModel, bottomRoom: Dp) {
    val theme = LocalTheme.current
    var guide by remember { mutableStateOf<JSONObject?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var picked by remember { mutableStateOf<Pair<JSONObject, JSONObject>?>(null) }
    val account = model.liveAccounts.firstOrNull() ?: return
    LaunchedEffect(account) {
        try {
            guide = model.core.obj("livetv.guide", JSONObject().put("accountId", account).put("hours", 6))
            problem = null
        } catch (e: CoreException) {
            problem = e.message ?: e.code
        }
    }
    val g = guide
    if (g == null) {
        Text(problem ?: "Loading the guide…", color = theme.textDim.toColor(), modifier = Modifier.padding(16.dp))
        return
    }
    val start = g.optLong("startMs")
    val end = g.optLong("endMs")
    val now = model.liveNowMs
    val channels = objects(g.optJSONArray("channels"))
    val hScroll = rememberScrollState()
    val density = LocalDensity.current
    val total = guideHour * ((end - start) / 3_600_000f)
    fun at(ms: Long): Dp = guideHour * ((ms - start) / 3_600_000f)
    // Where it opens: a little before now.
    LaunchedEffect(start) {
        val px = with(density) { (at(now) - 60.dp).toPx() }.toInt().coerceAtLeast(0)
        hScroll.scrollTo(px)
    }
    Column(Modifier.fillMaxSize()) {
        // The times.
        Row(Modifier.fillMaxWidth().height(28.dp)) {
            Box(Modifier.width(guideLabel))
            Box(Modifier.weight(1f).horizontalScroll(hScroll)) {
                Box(Modifier.width(total).height(28.dp)) {
                    val halfHours = ((end - start) / 1_800_000L).toInt()
                    for (i in 0 until halfHours) {
                        Text(clock(start + i * 1_800_000L), color = theme.textDim.toColor(), style = MaterialTheme.typography.labelSmall,
                            modifier = Modifier.offset(x = guideHour * (i / 2f) + 4.dp, y = 6.dp))
                    }
                }
            }
        }
        LazyColumn(contentPadding = PaddingValues(bottom = bottomRoom), modifier = Modifier.fillMaxSize()) {
            items(channels, key = { it.optString("id") }) { channel ->
                Row(Modifier.fillMaxWidth().height(guideRow)) {
                    Box(Modifier.width(guideLabel).height(guideRow).clickable {
                        model.playChannel(channel.optString("id"), channel.optString("name"))
                    }, contentAlignment = Alignment.Center) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            ChannelLogo(channel, 56.dp, 34.dp)
                            Text(channel.optString("number") + " " + channel.optString("name"), color = theme.text.toColor(),
                                style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.padding(horizontal = 4.dp))
                        }
                    }
                    Box(Modifier.weight(1f).horizontalScroll(hScroll)) {
                        Box(Modifier.width(total).height(guideRow)) {
                            for (p in objects(channel.optJSONArray("programs"))) {
                                val from = maxOf(p.optLong("startMs"), start)
                                val to = minOf(p.optLong("endMs"), end)
                                if (to <= from) continue
                                val live = isAiring(p, now)
                                Box(Modifier.offset(x = at(from)).width((at(to) - at(from) - 4.dp).coerceAtLeast(6.dp))
                                    .padding(vertical = 3.dp).height(guideRow - 6.dp)
                                    .then(if (live) Modifier.glassLens(RoundedCornerShape(12.dp))
                                          else Modifier.glassCard(RoundedCornerShape(12.dp), theme.surface.toColor()))
                                    .clickable { picked = Pair(channel, p) }.padding(horizontal = 8.dp, vertical = 6.dp)) {
                                    Column {
                                        Text(p.optString("name"), color = theme.text.toColor(), style = MaterialTheme.typography.bodySmall,
                                            fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(clock(p.optLong("startMs")) + " – " + clock(p.optLong("endMs")), color = theme.textDim.toColor(),
                                            style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }
                            if (now in start..end) Box(Modifier.offset(x = at(now)).width(2.dp).height(guideRow).background(liveRed))
                        }
                    }
                }
            }
        }
    }
    val choice = picked
    if (choice != null) {
        val channel = choice.first
        val p = choice.second
        AlertDialog(
            onDismissRequest = { picked = null },
            containerColor = theme.surfaceHigh.toColor(),
            title = { Text(p.optString("name"), color = theme.text.toColor()) },
            text = {
                Column {
                    Text(channel.optString("number") + "  " + channel.optString("name") + "  ·  " +
                        clock(p.optLong("startMs")) + " – " + clock(p.optLong("endMs")),
                        color = theme.textDim.toColor(), style = MaterialTheme.typography.labelLarge)
                    if (p.optString("episodeTitle").isNotBlank()) Text(p.optString("episodeTitle"), color = theme.text.toColor(),
                        style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 6.dp))
                    if (p.optString("overview").isNotBlank()) Text(p.optString("overview"), color = theme.text.toColor(),
                        style = MaterialTheme.typography.bodySmall, maxLines = 8, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(top = 8.dp))
                }
            },
            confirmButton = {
                if (isAiring(p, now)) TextButton(onClick = {
                    picked = null
                    model.playChannel(channel.optString("id"), channel.optString("name"))
                }) { Text("Watch now") }
                else TextButton(onClick = { picked = null }) { Text("Close") }
            },
            dismissButton = { if (isAiring(p, now)) TextButton(onClick = { picked = null }) { Text("Close") } },
        )
    }
}

/** The player's bottom line for a channel, where the timeline would be: LIVE, what's on and when it ends. */
@Composable
fun LiveBar(state: JSONObject) {
    val program = state.optJSONObject("program")
    Row(Modifier.fillMaxWidth().padding(bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        LiveBadge()
        if (program != null) {
            Text(clock(program.optLong("startMs")) + " – " + clock(program.optLong("endMs")), color = Color.White.copy(alpha = 0.85f),
                style = MaterialTheme.typography.labelMedium, modifier = Modifier.padding(start = 10.dp))
            Text(programTitle(program), color = Color.White, style = MaterialTheme.typography.bodyMedium, maxLines = 1,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = 10.dp).weight(1f, fill = false))
        }
    }
}
