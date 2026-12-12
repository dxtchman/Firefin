// Live TV: the channel list with what's on, the guide, and changing channel while watching. See
// docs/core-commands.md. Playing a channel is video.open with the channel's id (the video player knows channels).
#include "firefin/livetv.hpp"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <ctime>
#include <map>

#include "firefin/core.hpp"
#include "firefin/error.hpp"
#include "firefin/log.hpp"
#include "params.hpp"

namespace firefin {

namespace {

// Days from 1970-01-01 to a date (Howard Hinnant's days_from_civil).
int64_t daysFromCivil(int y, int m, int d) {
    y -= m <= 2;
    const int64_t era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = static_cast<unsigned>(y - era * 400);
    const unsigned doy = static_cast<unsigned>((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1);
    const unsigned doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + static_cast<int64_t>(doe) - 719468;
}

constexpr int64_t kHour = 3600 * 1000;

} // namespace

int64_t liveNowMs() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch())
        .count();
}

int64_t isoToMs(const std::string& iso) {
    if (iso.size() < 19 || iso[4] != '-' || iso[7] != '-' || (iso[10] != 'T' && iso[10] != ' ')) return 0;
    const auto num = [&](size_t at, size_t n) {
        int v = 0;
        for (size_t i = at; i < at + n; i++) {
            if (i >= iso.size() || iso[i] < '0' || iso[i] > '9') return -1;
            v = v * 10 + (iso[i] - '0');
        }
        return v;
    };
    const int y = num(0, 4), mo = num(5, 2), d = num(8, 2), h = num(11, 2), mi = num(14, 2), s = num(17, 2);
    if (y < 1970 || mo < 1 || mo > 12 || d < 1 || d > 31 || h < 0 || mi < 0 || s < 0) return 0;
    size_t at = 19;
    int64_t ms = 0;
    if (at < iso.size() && iso[at] == '.') {
        int64_t scale = 100;
        for (at++; at < iso.size() && iso[at] >= '0' && iso[at] <= '9'; at++) {
            ms += (iso[at] - '0') * scale;
            scale /= 10;
        }
    }
    int64_t offsetMin = 0;
    if (at + 6 <= iso.size() && (iso[at] == '+' || iso[at] == '-')) {
        const int oh = num(at + 1, 2), om = num(at + 4, 2);
        if (oh >= 0 && om >= 0) offsetMin = (oh * 60 + om) * (iso[at] == '+' ? 1 : -1);
    }
    return ((daysFromCivil(y, mo, d) * 86400 + h * 3600 + mi * 60 + s) - offsetMin * 60) * 1000 + ms;
}

std::string msToIso(int64_t ms) {
    const std::time_t t = static_cast<std::time_t>(ms / 1000);
    std::tm tm{};
#if defined(_WIN32)
    gmtime_s(&tm, &t);
#else
    gmtime_r(&t, &tm);
#endif
    char buf[64];
    std::snprintf(buf, sizeof buf, "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ", tm.tm_year + 1900, tm.tm_mon + 1, tm.tm_mday,
                  tm.tm_hour, tm.tm_min, tm.tm_sec, static_cast<int>(ms % 1000));
    return buf;
}

double programProgress(const LiveProgram& p, int64_t nowMs) {
    if (p.endMs <= p.startMs || nowMs <= p.startMs) return 0;
    if (nowMs >= p.endMs) return 1;
    return static_cast<double>(nowMs - p.startMs) / static_cast<double>(p.endMs - p.startMs);
}

Json toJson(const LiveProgram& p) {
    Json j{{"id", p.id}, {"channelId", p.channelId}, {"name", p.name}, {"startMs", p.startMs}, {"endMs", p.endMs}};
    if (!p.episodeTitle.empty()) j["episodeTitle"] = p.episodeTitle;
    if (!p.overview.empty()) j["overview"] = p.overview;
    if (!p.image.empty()) j["image"] = p.image;
    if (!p.genres.empty()) j["genres"] = p.genres;
    if (p.year > 0) j["year"] = p.year;
    if (p.season >= 0) j["season"] = p.season;
    if (p.episode >= 0) j["episode"] = p.episode;
    for (const auto& [key, on] : std::initializer_list<std::pair<const char*, bool>>{
             {"isMovie", p.isMovie}, {"isSeries", p.isSeries}, {"isNews", p.isNews}, {"isSports", p.isSports},
             {"isKids", p.isKids}, {"isLive", p.isLive}, {"isPremiere", p.isPremiere}, {"isRepeat", p.isRepeat}})
        if (on) j[key] = true;
    return j;
}

Json toJson(const LiveChannel& c, int64_t nowMs) {
    Json j{{"id", c.id}, {"name", c.name}, {"number", c.number}, {"logo", c.logo}};
    if (c.now) {
        j["now"] = toJson(*c.now);
        j["progress"] = programProgress(*c.now, nowMs);
    } else {
        j["now"] = nullptr;
        j["progress"] = 0;
    }
    j["next"] = c.next ? toJson(*c.next) : Json(nullptr);
    return j;
}

namespace {

using namespace params;

// Fills in what's on now and next from the guide's programmes (sorted by start): the server's own "current
// programme" is kept when it has one that's still on.
void applyGuide(std::vector<LiveChannel>& channels, const std::vector<LiveProgram>& guide, int64_t nowMs) {
    std::map<std::string, std::vector<const LiveProgram*>> byChannel;
    for (const auto& p : guide) byChannel[p.channelId].push_back(&p);
    for (auto& c : channels) {
        if (c.now && c.now->endMs <= nowMs) c.now.reset();
        const auto it = byChannel.find(c.id);
        if (it == byChannel.end()) continue;
        for (const LiveProgram* p : it->second) {
            if (!c.now && p->startMs <= nowMs && nowMs < p->endMs) c.now = *p;
            else if (p->startMs >= nowMs && (!c.now || p->startMs >= c.now->endMs - 1000) && !c.next) c.next = *p;
        }
        // The server's current programme may carry less than the guide's entry for it: take the guide's.
        if (c.now)
            for (const LiveProgram* p : it->second)
                if (p->id == c.now->id) c.now = *p;
    }
}

} // namespace

void Core::registerLiveTvCommands() {
    // Which signed-in servers have Live TV: for the chip in the Media tab.
    commands_["livetv.info"] = [this](const Json& p) {
        Json out = Json::array();
        const std::string only = optString(p, "accountId");
        for (const Account& a : accounts()) {
            if (!only.empty() && a.id != only) continue;
            bool enabled = false;
            try {
                Open o = open(a.id);
                enabled = o.connector->liveTvAvailable(o.session);
            } catch (const std::exception& e) {
                log::debug("livetv", std::string("Live TV not checked: ") + e.what());
            }
            out.push_back(Json{{"accountId", a.id}, {"serverName", a.server.name}, {"enabled", enabled}});
        }
        return Json{{"accounts", out}};
    };

    // Every channel with what's on now (and how far in it is) and what's next.
    commands_["livetv.channels"] = [this](const Json& p) {
        Open o = open(requireString(p, "accountId"));
        const int64_t now = liveNowMs();
        std::vector<LiveChannel> channels = o.connector->liveChannels(o.session);
        try {
            const int limit = static_cast<int>(std::max<size_t>(400, channels.size() * 12));
            applyGuide(channels, o.connector->liveGuide(o.session, now, now + 6 * kHour, {}, limit), now);
        } catch (const std::exception& e) {
            log::warn("livetv", std::string("No guide for what's next: ") + e.what());  // the list is still good
        }
        Json arr = Json::array();
        for (const auto& c : channels) arr.push_back(toJson(c, now));
        return Json{{"accountId", o.account.id}, {"nowMs", now}, {"channels", arr}};
    };

    // The guide grid: channels with their programmes over a window. start: ISO text or milliseconds since 1970
    // (default: half an hour ago); hours: 1 to 24 (default 4).
    commands_["livetv.guide"] = [this](const Json& p) {
        Open o = open(requireString(p, "accountId"));
        const int64_t now = liveNowMs();
        int64_t start = now - 30 * 60 * 1000;
        if (p.contains("start")) {
            if (p["start"].is_number()) start = p["start"].get<int64_t>();
            else if (p["start"].is_string() && isoToMs(p["start"].get<std::string>()) > 0) start = isoToMs(p["start"].get<std::string>());
            else throw Error(ErrorCode::InvalidArgument, "\"start\" must be a time");
        }
        const int hours = static_cast<int>(std::clamp<long long>(optInt(p, "hours", 4), 1, 24));
        const int64_t end = start + hours * kHour;
        const std::vector<std::string> wanted = optStrings(p, "channelIds");

        std::vector<LiveChannel> channels = o.connector->liveChannels(o.session);
        if (!wanted.empty())
            channels.erase(std::remove_if(channels.begin(), channels.end(),
                                          [&](const LiveChannel& c) {
                                              return std::find(wanted.begin(), wanted.end(), c.id) == wanted.end();
                                          }),
                           channels.end());
        std::vector<std::string> ids;
        for (const auto& c : channels) ids.push_back(c.id);
        const std::vector<LiveProgram> guide =
            channels.empty() ? std::vector<LiveProgram>{}
                             : o.connector->liveGuide(o.session, start, end, ids,
                                                      static_cast<int>(std::max<size_t>(800, channels.size() * hours * 12)));
        std::map<std::string, Json> perChannel;
        for (const auto& pr : guide) {
            Json& arr = perChannel[pr.channelId];
            if (!arr.is_array()) arr = Json::array();
            arr.push_back(toJson(pr));
        }
        Json arr = Json::array();
        for (const auto& c : channels) {
            Json j = toJson(c, now);
            const auto it = perChannel.find(c.id);
            j["programs"] = it != perChannel.end() ? it->second : Json::array();
            arr.push_back(std::move(j));
        }
        return Json{{"accountId", o.account.id}, {"startMs", start}, {"endMs", end}, {"nowMs", now}, {"channels", arr}};
    };

    // Channel up (offset 1) or down (-1) from the one playing, wrapping round.
    commands_["video.channel"] = [this](const Json& p) {
        const int offset = static_cast<int>(optInt(p, "offset", 1));
        VideoPlayer& v = videoPlayer();
        const Json st = v.state();
        if (!st.value("active", false) || !st.value("live", false))
            throw Error(ErrorCode::InvalidArgument, "No channel is playing");
        const std::string accountId = st.value("accountId", std::string());
        const std::string current = st.value("itemId", std::string());
        Open o = open(accountId);
        const std::vector<LiveChannel> channels = o.connector->liveChannels(o.session);
        if (channels.size() < 2) throw Error(ErrorCode::NotFound, "There's no other channel");
        size_t at = 0;
        for (size_t i = 0; i < channels.size(); i++)
            if (channels[i].id == current) at = i;
        const long long n = static_cast<long long>(channels.size());
        const size_t to = static_cast<size_t>(((static_cast<long long>(at) + offset) % n + n) % n);
        VideoOpen open;
        open.accountId = accountId;
        open.itemId = channels[to].id;
        v.open(open);
        return v.state();
    };
}

} // namespace firefin
