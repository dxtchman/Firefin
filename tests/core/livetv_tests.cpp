// Live TV through the command bus against the pretend server: whether it's set up, the channels with what's on
// now and next, the guide window, and the times as the server writes them.
#include <doctest.h>

#include <memory>

#include "fake_server.hpp"
#include "firefin/core.hpp"
#include "firefin/livetv.hpp"

using namespace firefin;

namespace {

struct LiveFixture {
    fftest::FakeJellyfin server;
    std::unique_ptr<Core> core;
    std::string accountId;

    LiveFixture() {
        CoreConfig c;
        c.dataDir = ":memory:";
        c.platform = "test";
        c.deviceName = "Test phone";
        c.audioOutput = "null";
        core = std::make_unique<Core>(c);
        core->setHttp(std::make_unique<fftest::Forward>(server));
        Json found = ok("server.discover", {{"address", "192.168.1.20"}});
        accountId = ok("auth.signIn", {{"server", found}, {"username", "andy"}, {"password", "hunter2"}})["id"];
    }
    ~LiveFixture() { core.reset(); }

    Json ok(const std::string& method, const Json& params = Json::object()) {
        Json r = core->call(method, params);
        INFO(method << " -> " << r.dump().substr(0, 3000));
        REQUIRE(r["ok"] == true);
        return r["result"];
    }
    Json fail(const std::string& method, const Json& params = Json::object()) {
        Json r = core->call(method, params);
        INFO(method << " -> " << r.dump().substr(0, 3000));
        REQUIRE(r["ok"] == false);
        return r["error"];
    }
};

} // namespace

TEST_CASE("times as servers write them become milliseconds and back") {
    CHECK(isoToMs("1970-01-01T00:00:00Z") == 0);  // 0 also means "not a time"
    CHECK(isoToMs("2026-12-06T17:16:40.5Z") == 1796577400500LL);
    CHECK(isoToMs("2026-12-06T17:16:40.0000000Z") == 1796577400000LL);
    CHECK(isoToMs("2026-12-06T19:16:40+02:00") == 1796577400000LL);
    CHECK(isoToMs("soon") == 0);
    CHECK(msToIso(1796577400500LL) == "2026-12-06T17:16:40.500Z");

    LiveProgram p;
    p.startMs = 1000;
    p.endMs = 3000;
    CHECK(programProgress(p, 500) == 0);
    CHECK(programProgress(p, 2000) == doctest::Approx(0.5));
    CHECK(programProgress(p, 4000) == 1);
}

TEST_CASE("the core knows whether the server has Live TV") {
    LiveFixture f;
    Json info = f.ok("livetv.info");
    REQUIRE(info["accounts"].size() == 1);
    CHECK(info["accounts"][0]["accountId"] == f.accountId);
    CHECK(info["accounts"][0]["enabled"] == true);

    f.server.liveTv = false;
    CHECK(f.ok("livetv.info", {{"accountId", f.accountId}})["accounts"][0]["enabled"] == false);
    f.fail("livetv.channels", {{"accountId", f.accountId}});
}

TEST_CASE("channels come in number order with what's on now and what's next") {
    LiveFixture f;
    Json r = f.ok("livetv.channels", {{"accountId", f.accountId}});
    const int64_t now = r["nowMs"].get<int64_t>();
    const Json& ch = r["channels"];
    REQUIRE(ch.size() == 3);
    // The server listed 10, 1, 2: by number that's 1, 2, 10.
    CHECK(ch[0]["name"] == "Animation Domination");
    CHECK(ch[1]["number"] == "2");
    CHECK(ch[2]["name"] == "Prestige");
    CHECK(ch[2]["number"] == "10");
    CHECK(ch[0]["logo"].get<std::string>().find("/Items/clip-ch1/Images/Primary") != std::string::npos);
    for (const Json& c : ch) {
        REQUIRE(c["now"].is_object());
        const int64_t start = c["now"]["startMs"].get<int64_t>(), end = c["now"]["endMs"].get<int64_t>();
        CHECK(start <= now);
        CHECK(end > now);
        CHECK(end - start == 3600000);
        CHECK(c["progress"].get<double>() == doctest::Approx(double(now - start) / double(end - start)).epsilon(0.001));
        CHECK(c["now"]["channelId"] == c["id"]);
        REQUIRE(c["next"].is_object());
        CHECK(c["next"]["startMs"] == end);
        CHECK(c["now"]["image"].get<std::string>().find("/Images/Primary") != std::string::npos);
    }
}

TEST_CASE("the guide covers a window, one row of programmes per channel") {
    LiveFixture f;
    const int64_t hour = 3600000;
    const int64_t start = (1796577400000LL / hour) * hour;  // on the hour
    Json r = f.ok("livetv.guide", {{"accountId", f.accountId}, {"start", start}, {"hours", 3}});
    CHECK(r["startMs"] == start);
    CHECK(r["endMs"] == start + 3 * hour);
    REQUIRE(r["channels"].size() == 3);
    for (const Json& c : r["channels"]) {
        const Json& programs = c["programs"];
        REQUIRE(programs.size() >= 3);
        CHECK(programs[0]["startMs"].get<int64_t>() <= start);
        for (size_t i = 1; i < programs.size(); i++) CHECK(programs[i]["startMs"] == programs[i - 1]["endMs"]);
        CHECK(programs.back()["startMs"].get<int64_t>() <= start + 3 * hour);
    }
    CHECK(r["channels"][0]["programs"][0]["overview"].get<std::string>().find("About show") == 0);

    // One channel, the start given as text.
    Json one = f.ok("livetv.guide", {{"accountId", f.accountId}, {"start", msToIso(start)}, {"channelIds", Json::array({"clip-ch2"})}});
    REQUIRE(one["channels"].size() == 1);
    CHECK(one["channels"][0]["id"] == "clip-ch2");
    CHECK(one["endMs"] == start + 4 * hour);  // four hours when not said
    CHECK(f.ok("livetv.guide", {{"accountId", f.accountId}, {"start", start}, {"hours", 99}})["endMs"] == start + 24 * hour);

    f.fail("livetv.guide", {{"accountId", f.accountId}, {"start", "later"}});
    f.fail("livetv.guide");
}
