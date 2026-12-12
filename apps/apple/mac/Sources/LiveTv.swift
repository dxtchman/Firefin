import AppKit
import SwiftUI

// Live TV (docs/core-commands.md, "Live TV"): the channels with what's on, the guide grid, Media Home's row and the
// bar over the video window. Everything comes from the core's livetv.* commands; playing is video.open.

private let liveRed = Color(hex: "#E5383B")

private func liveTime(_ ms: Int) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .omitted, time: .shortened)
}

private func liveNowMs(_ date: Date) -> Int {
    Int(date.timeIntervalSince1970 * 1000)
}

/// How far into a programme it is, 0 to 1.
private func liveProgress(_ p: JSON, _ now: Int) -> Double {
    let s = p.i("startMs"), e = p.i("endMs")
    guard e > s else { return 0 }
    return min(1, max(0, Double(now - s) / Double(e - s)))
}

private func liveAiring(_ p: JSON, _ now: Int) -> Bool {
    p.i("startMs") <= now && now < p.i("endMs")
}

/// "Show  ·  Episode title"
private func liveTitle(_ p: JSON) -> String {
    [p.s("name"), p.s("episodeTitle")].filter { !$0.isEmpty }.joined(separator: "  ·  ")
}

/// The small red LIVE tag.
struct LiveBadge: View {
    var body: some View {
        Text("LIVE").font(.labelSmall.weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Capsule().fill(liveRed))
    }
}

/// A channel's logo in a small glass tile, else its number.
private struct LiveLogo: View {
    let channel: JSON
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let logo = channel.s("logo")
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07))
            if logo.isEmpty {
                Text(channel.s("number")).font(.titleSmall).foregroundStyle(G.dim)
            } else {
                RemoteImage(url: URL(string: logo), placeholder: nil, fit: true).padding(4)
            }
        }
        .frame(width: width, height: height)
    }
}

/// A thin line showing how far through a programme it is.
private struct LiveProgressLine: View {
    let fraction: Double

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(G.text).frame(width: g.size.width * fraction)
            }
        }
        .frame(height: 3)
    }
}

/// The Live TV section of Media: the channels, and the guide.
struct LiveTvPage: View {
    @EnvironmentObject var model: AppModel
    @State private var view = "channels"

    var body: some View {
        VStack(spacing: 0) {
            ChipRow(chips: [ChipItem(id: "channels", title: "Channels"), ChipItem(id: "guide", title: "Guide")],
                    selected: view, small: true) { id in view = id }
            TimelineView(.periodic(from: .now, by: 15)) { context in
                let now = liveNowMs(context.date)
                if view == "channels" {
                    LiveChannelList(now: now)
                } else {
                    LiveGuide(now: now)
                }
            }
        }
        .task { await model.refreshLive() }
    }
}

private struct LiveChannelList: View {
    @EnvironmentObject var model: AppModel
    let now: Int

    var body: some View {
        PageScroll {
            LazyVStack(spacing: 8) {
                if model.liveChannels.isEmpty {
                    Note("No channels yet.")
                }
                ForEach(Array(model.liveChannels.enumerated()), id: \.offset) { _, channel in
                    LiveChannelRow(channel: channel, now: now)
                }
                BottomRoom()
            }
            .padding(.top, 8)
        }
    }
}

private struct LiveChannelRow: View {
    @EnvironmentObject var model: AppModel
    let channel: JSON
    let now: Int

    var body: some View {
        let on = channel.o("now")
        let next = channel.o("next")
        Button { model.playChannel(channel) } label: {
            HStack(spacing: 12) {
                LiveLogo(channel: channel, width: 96, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text([channel.s("number"), channel.s("name")].filter { !$0.isEmpty }.joined(separator: "  "))
                        .font(.labelMedium.weight(.semibold)).foregroundStyle(G.dim).lineLimit(1)
                    Text(on.isEmpty ? "Nothing in the guide" : liveTitle(on))
                        .font(.bodyMedium.weight(.semibold)).foregroundStyle(G.text).lineLimit(1)
                    if !on.isEmpty { LiveProgressLine(fraction: liveProgress(on, now)) }
                    if !next.isEmpty {
                        Text("Next · \(liveTime(next.i("startMs")))  \(next.s("name"))")
                            .font(.bodySmall).foregroundStyle(G.dim).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .padding(.horizontal, 16)
    }
}

/// Media Home's Live TV row: what's on now, channel by channel.
struct LiveNowRow: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if !model.liveChannels.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader("Live TV")
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    let now = liveNowMs(context.date)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 12) {
                            ForEach(Array(model.liveChannels.enumerated()), id: \.offset) { _, channel in
                                card(channel, now)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    private func card(_ channel: JSON, _ now: Int) -> some View {
        let on = channel.o("now")
        return Button { model.playChannel(channel) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    LiveLogo(channel: channel, width: 60, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text([channel.s("number"), channel.s("name")].filter { !$0.isEmpty }.joined(separator: "  "))
                            .font(.labelMedium.weight(.semibold)).foregroundStyle(G.dim).lineLimit(1)
                        Text(on.isEmpty ? "Nothing on" : on.s("name"))
                            .font(.bodyMedium.weight(.semibold)).foregroundStyle(G.text).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                LiveProgressLine(fraction: on.isEmpty ? 0 : liveProgress(on, now))
            }
            .padding(10)
            .frame(width: 250)
            .glassCard(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.97))
    }
}

private struct LivePick: Identifiable {
    let id = UUID()
    let channel: JSON
    let program: JSON
}

/// The guide grid: channels down the left, time across (the rows scroll sideways together), a red line at now.
/// Click a programme: what it is, and Watch when it's on.
private struct LiveGuide: View {
    @EnvironmentObject var model: AppModel
    let now: Int
    @State private var guide: JSON?
    @State private var problem: String?
    @State private var picked: LivePick?
    private let hour: CGFloat = 260
    private let labelWidth: CGFloat = 140
    private let rowHeight: CGFloat = 66

    var body: some View {
        Group {
            if let g = guide {
                grid(g)
            } else {
                Note(problem ?? "Loading the guide…", error: problem != nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await load() }
        .sheet(item: $picked) { pick in
            LiveDetails(pick: pick, now: now,
                        watch: { picked = nil; model.playChannel(pick.channel) },
                        close: { picked = nil })
        }
    }

    private func load() async {
        guard guide == nil, let account = model.liveAccounts.first else { return }
        do {
            guide = try await Core.shared.obj("livetv.guide", ["accountId": account, "hours": 6])
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    private func x(_ ms: Int, _ start: Int) -> CGFloat {
        CGFloat(ms - start) / 3_600_000 * hour
    }

    private func grid(_ g: JSON) -> some View {
        let start = g.i("startMs"), end = g.i("endMs")
        let channels = g.a("channels")
        let total = x(end, start)
        return ScrollViewReader { proxy in
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 0) {
                    // The channels.
                    VStack(spacing: 0) {
                        Color.clear.frame(width: labelWidth, height: 30)
                        ForEach(Array(channels.enumerated()), id: \.offset) { _, channel in
                            Button { model.playChannel(channel) } label: {
                                HStack(spacing: 8) {
                                    LiveLogo(channel: channel, width: 54, height: 36)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(channel.s("number")).font(.labelSmall).foregroundStyle(G.dim)
                                        Text(channel.s("name")).font(.labelMedium.weight(.semibold)).foregroundStyle(G.text).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .frame(width: labelWidth, height: rowHeight, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    // The programmes.
                    ScrollView(.horizontal, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 0) {
                            ZStack(alignment: .topLeading) {
                                Color.clear.frame(width: total, height: 30)
                                ForEach(0..<max(0, (end - start) / 1_800_000), id: \.self) { i in
                                    Text(liveTime(start + i * 1_800_000)).font(.labelMedium).foregroundStyle(G.dim)
                                        .offset(x: x(start + i * 1_800_000, start) + 4, y: 7)
                                }
                                Color.clear.frame(width: 1, height: 1).id("now").offset(x: max(0, x(now, start) - 80))
                            }
                            ForEach(Array(channels.enumerated()), id: \.offset) { _, channel in
                                row(channel, start: start, end: end, total: total)
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            if now >= start && now <= end {
                                Rectangle().fill(liveRed).frame(width: 2).offset(x: x(now, start) - 1, y: 30)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                BottomRoom()
            }
            .onAppear { proxy.scrollTo("now", anchor: .leading) }
        }
    }

    private func row(_ channel: JSON, start: Int, end: Int, total: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(channel.a("programs").enumerated()), id: \.offset) { _, p in
                let from = max(p.i("startMs"), start), to = min(p.i("endMs"), end)
                if to > from {
                    cell(channel, p, width: max(6, x(to, start) - x(from, start) - 4))
                        .offset(x: x(from, start), y: 3)
                }
            }
        }
        .frame(width: total, height: rowHeight, alignment: .topLeading)
    }

    @ViewBuilder
    private func cell(_ channel: JSON, _ p: JSON, width: CGFloat) -> some View {
        let live = liveAiring(p, now)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button { picked = LivePick(channel: channel, program: p) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(p.s("name")).font(.bodySmall.weight(.semibold)).foregroundStyle(G.text).lineLimit(1)
                Text("\(liveTime(p.i("startMs"))) – \(liveTime(p.i("endMs")))").font(.labelSmall).foregroundStyle(G.dim).lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(width: width, height: rowHeight - 6, alignment: .leading)
            .modifier(LiveCellGlass(live: live, shape: shape))
        }
        .buttonStyle(.plain)
    }
}

private struct LiveCellGlass: ViewModifier {
    let live: Bool
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        if live {
            content.glassLens(shape)
        } else {
            content.glassCard(shape)
        }
    }
}

/// A programme: what it is and when, and Watch when it's on now.
private struct LiveDetails: View {
    let pick: LivePick
    let now: Int
    let watch: () -> Void
    let close: () -> Void

    var body: some View {
        let p = pick.program
        VStack(alignment: .leading, spacing: 10) {
            Text(p.s("name")).font(.titleLarge).foregroundStyle(G.text)
            Text("\(pick.channel.s("number"))  \(pick.channel.s("name"))  ·  \(liveTime(p.i("startMs"))) – \(liveTime(p.i("endMs")))")
                .font(.labelLarge).foregroundStyle(G.dim)
            if !p.s("episodeTitle").isEmpty {
                Text(p.s("episodeTitle")).font(.bodyMedium).foregroundStyle(G.text)
            }
            if !p.s("overview").isEmpty {
                Text(p.s("overview")).font(.bodyMedium).foregroundStyle(G.text).lineLimit(8)
            }
            HStack {
                Spacer()
                Button("Close", action: close)
                if liveAiring(p, now) {
                    Button("Watch now", action: watch).keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 6)
        }
        .padding(24)
        .frame(width: 460)
        .background(G.surfaceHigh)
    }
}

/// Over the video window while a channel plays: LIVE, the channel and what's on (Up and Down change channel).
struct LiveVideoOverlay: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let state = model.videoState
        if state.b("live") {
            let program = state.o("program")
            HStack(spacing: 10) {
                LiveBadge()
                Text(state.o("item").s("name")).font(.titleSmall.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                if !program.isEmpty {
                    Text(liveTitle(program)).font(.bodyMedium).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, 20)
        }
    }
}
