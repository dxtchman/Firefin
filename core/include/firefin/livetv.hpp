#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

#include "firefin/json.hpp"

// Live TV from a server's tuners and guide (Jellyfin and Emby; ErsatzTV channels come through Jellyfin the same
// way): channels, what's on them, and the guide. Screens never talk to a tuner; they go through the server.
namespace firefin {

struct LiveProgram {
    std::string id;
    std::string channelId;
    std::string name;
    std::string episodeTitle;
    std::string overview;
    std::string start;           // ISO 8601, as the server wrote it
    std::string end;
    int64_t startMs = 0;         // the same, in milliseconds since 1970
    int64_t endMs = 0;
    std::vector<std::string> genres;
    std::string image;           // absolute URL, "" when there is none
    int year = 0;
    int season = -1;
    int episode = -1;
    bool isMovie = false;
    bool isSeries = false;
    bool isNews = false;
    bool isSports = false;
    bool isKids = false;
    bool isLive = false;         // a live broadcast (not a rerun or a recording)
    bool isPremiere = false;
    bool isRepeat = false;
};

struct LiveChannel {
    std::string id;
    std::string name;
    std::string number;          // "1", "4.2": text, as the tuner numbers it
    std::string logo;            // absolute URL, "" when there is none
    std::optional<LiveProgram> now;
    std::optional<LiveProgram> next;
};

// "2026-12-06T17:16:40.77868Z" as milliseconds since 1970; 0 when it isn't a time.
int64_t isoToMs(const std::string& iso);
// Milliseconds since 1970 as "2026-12-06T17:16:40.000Z".
std::string msToIso(int64_t ms);
int64_t liveNowMs();

// How far into the programme it is, 0..1 (0 before it starts, 1 once it's over).
double programProgress(const LiveProgram& p, int64_t nowMs);

Json toJson(const LiveProgram& p);
// With the progress of "now" worked out against nowMs.
Json toJson(const LiveChannel& c, int64_t nowMs);

} // namespace firefin
