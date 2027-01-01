// Standalone tests for the exact codec and capability dispatch used by the
// future IPC adapter. Fake Backend has no real-world side effects.
#include "mull_protocol.h"

#include <cstdlib>
#include <iostream>
#include <string>

using namespace mull_protocol;

namespace
{
int checks = 0;
#define REQUIRE(expr) do { \
    ++checks; \
    if (!(expr)) { std::cerr << "FAIL line " << __LINE__ << ": " #expr << '\n'; std::exit(1); } \
} while (0)

const std::string request_id = "10000000-0000-4000-8000-000000000001";
const std::string room_id = "20000000-0000-4000-8000-000000000002";
const std::string region_id = "30000000-0000-4000-8000-000000000003";
const std::string head = "{\"v\":1,\"id\":\"" + request_id + "\",";
const std::string topology = head + "\"op\":\"topology.page\",\"cursor\":0,\"limit\":8}";
const std::string revision = head + "\"op\":\"room.revision\",\"room\":\"" + room_id + "\"}";
std::string proposal(std::string_view op, std::string_view token, std::string_view destination)
{
    return head + "\"op\":\"" + std::string(op) + "\",\"room\":\"" + room_id +
        "\",\"revision\":\"" + std::string(token) + "\",\"region\":" + std::string(destination) + "}";
}
std::string quoted(const std::string &value) { return "\"" + value + "\""; }

struct FakeBackend : Backend
{
    int page_calls = 0, revision_calls = 0, check_calls = 0, set_calls = 0, writes = 0;
    std::string stamp = "epoch/room/1/none";
    std::optional<std::string> region;
    Status override_status = Status::Ok;
    std::string topology_json = "{\"schema\":2,\"records\":[]}";
    bool bad_token = false;
    int calls() const { return page_calls + revision_calls + check_calls + set_calls; }

    ValueResult topology_page(int cursor, int limit) override
    {
        ++page_calls;
        REQUIRE(cursor == 0 && limit == 8);
        return {override_status, topology_json};
    }
    ValueResult room_revision(const std::string &room) override
    {
        ++revision_calls;
        if (room != room_id) return {Status::InvalidRoom, {}};
        return {override_status, bad_token ? "bad\"token" : stamp};
    }
    Status validate(const Proposal &p) const
    {
        if (override_status != Status::Ok) return override_status;
        if (p.room != room_id) return Status::InvalidRoom;
        if (p.revision != stamp) return Status::StaleRevision;
        if (p.region && *p.region != region_id) return Status::InvalidRegion;
        return Status::Ok;
    }
    Status region_check(const Proposal &p) override
    {
        ++check_calls;
        return validate(p);
    }
    ValueResult bridge_create(const std::string &first, const std::string &second) override
    {
        ++set_calls;
        if (first != room_id || second != region_id) return {Status::InvalidRoom, {}};
        if (override_status != Status::Ok) return {override_status, {}};
        ++writes;
        return {Status::Ok, "40000000-0000-4000-8000-000000000004"};
    }
    Status region_set(const Proposal &p) override
    {
        ++set_calls;
        const auto status = validate(p);
        if (status == Status::Ok && p.region != region)
        {
            region = p.region;
            ++writes;
            stamp = "epoch/room/" + std::to_string(writes + 1) + "/membership";
        }
        return status;
    }
};

std::string expect(Status status, std::string_view data = "null", bool correlate = true)
{
    return "{\"v\":1,\"id\":" + (correlate ? quoted(request_id) : "null") +
        ",\"status\":\"" + status_name(status) + "\",\"data\":" + std::string(data) + "}";
}

void strict_codec()
{
    const auto bridge = head + "\"op\":\"prototype.bridge.create\",\"first\":\"" + room_id + "\",\"second\":\"" + region_id + "\"}";
    REQUIRE(parse(bridge).status == Status::Ok && parse(bridge).request.op == Operation::BridgeCreate);
    REQUIRE(parse(head + "\"op\":\"prototype.bridge.create\",\"first\":\"" + room_id + "\",\"second\":\"" + room_id + "\"}").status == Status::InvalidRequest);
    const auto page = parse(topology);
    REQUIRE(page.status == Status::Ok && page.request.id == request_id);
    REQUIRE(page.request.op == Operation::TopologyPage && page.request.cursor == 0 && page.request.limit == 8);
    const auto order = parse("{\t\"limit\":1, \"cursor\":2147483647,\"op\":\"topology.page\",\"id\":\"" +
                             request_id + "\",\"v\":1 }");
    REQUIRE(order.status == Status::Ok && order.request.cursor == 2147483647);
    REQUIRE(parse(revision).request.proposal.room == room_id);
    const auto move = parse(proposal("room.region.set", "opaque-~._/token", quoted(region_id)));
    REQUIRE(move.status == Status::Ok && move.request.op == Operation::RegionSet);
    REQUIRE(move.request.proposal.region == region_id && move.request.proposal.revision == "opaque-~._/token");
    const auto detach = parse(proposal("room.region.check", "opaque", "null"));
    REQUIRE(detach.status == Status::Ok && detach.request.op == Operation::RegionCheck && !detach.request.proposal.region);
    REQUIRE(parse("{\"v\":2,\"id\":\"" + request_id + "\",\"op\":\"future\"}").status == Status::UnsupportedVersion);

    const std::string cursor_head = head + "\"op\":\"topology.page\",\"limit\":1,\"cursor\":";
    const std::string limit_head = head + "\"op\":\"topology.page\",\"cursor\":0,\"limit\":";
    const std::string invalid[] = {
        "", "{}", "[]", "null", "true", topology + "{}", topology + "\r", topology + "\n",
        topology.substr(0, topology.size() - 1) + ",}",
        topology.substr(0, topology.size() - 1) + ",\"role\":\"RoomEditor\"}",
        topology.substr(0, topology.size() - 1) + ",\"limit\":1}",
        topology.substr(0, topology.size() - 1) + ",\"v\":1}",
        topology.substr(0, topology.size() - 1) + ",\"id\":\"" + request_id + "\"}",
        topology.substr(0, topology.size() - 1) + ",\"op\":\"room.region.set\"}",
        topology.substr(0, topology.size() - 1) + ",\"room\":\"" + room_id + "\"}",
        head + "\"op\":\"topology.page\",\"limit\":8}", head + "\"op\":\"@dig\"}",
        head + "\"op\":\"room.revision\",\"room\":\"#1\"}",
        head + "\"op\":\"room.revision\",\"room\":\"20000000-0000-4000-8000-00000000000A\"}",
        head + "\"op\":\"room.revision\",\"room\":\"20000000-0000-3000-8000-000000000002\"}",
        head + "\"op\":\"room.revision\",\"room\":\"20000000-0000-4000-0000-000000000002\"}",
        head + "\"op\":\"room.revision\",\"room\":null}",
        head + "\"op\":\"room.revision\",\"room\":{}}",
        "{\"v\":1,\"id\":\"not-a-uuid\",\"op\":\"topology.page\",\"cursor\":0,\"limit\":1}",
        "{\"v\":\"1\",\"id\":\"" + request_id + "\",\"op\":\"room.revision\",\"room\":\"" + room_id + "\"}",
        cursor_head + "01}", cursor_head + "-1}", cursor_head + "2147483648}",
        cursor_head + "0.0}", cursor_head + "1e0}", cursor_head + "\"0\"}",
        limit_head + "0}", limit_head + "9}", limit_head + "true}", limit_head + "null}",
        proposal("room.region.set", "opaque", "\"none\""),
        proposal("room.region.set", "opaque", "[]"),
        proposal("room.region.set", "opaque", "false"),
        proposal("room.region.set", "", "null"),
        proposal("room.region.set", std::string(132, 'a'), "null"),
        proposal("room.region.set", "[mullroomrevision(#1)]", "null"),
        proposal("room.region.set", "token\\u0061", "null"),
        proposal("room.region.set", "token\\n", "null"),
        proposal("room.region.set", "token with space", "null"),
        proposal("room.region.set", "token\n", "null"),
        proposal("room.region.set", "token\xC3\xA9", "null"),
        std::string(topology) + std::string(1, '\0'),
        topology + std::string(max_request_bytes, ' ')
    };
    FakeBackend backend;
    for (const auto &bad : invalid)
    {
        REQUIRE(parse(std::string_view(bad.data(), bad.size())).status == Status::InvalidRequest);
        REQUIRE(dispatch(Role::RoomEditor, std::string_view(bad.data(), bad.size()), backend) ==
            expect(Status::InvalidRequest, "null", false));
    }
    REQUIRE(backend.calls() == 0);
    REQUIRE(parse(topology + std::string(max_request_bytes - topology.size(), ' ')).status == Status::Ok);
    REQUIRE(parse(proposal("room.region.set", std::string(max_revision_bytes, 'x'), "null")).status == Status::Ok);
    std::cout << "MULL v1 strict envelope, field types and input bounds: passed\n";
}

void permissions_and_results()
{
    FakeBackend backend;
    const std::string move = proposal("room.region.set", backend.stamp, quoted(region_id));
    const std::string check = proposal("room.region.check", backend.stamp, quoted(region_id));
    REQUIRE(dispatch(Role::None, topology, backend) == expect(Status::Forbidden, "null", false));
    REQUIRE(dispatch(static_cast<Role>(99), move, backend) == expect(Status::Forbidden, "null", false));
    REQUIRE(dispatch(Role::None, "malformed", backend) == expect(Status::Forbidden, "null", false));
    REQUIRE(dispatch(Role::Reader, move, backend) == expect(Status::Forbidden));
    REQUIRE(dispatch(Role::Reader, check, backend) == expect(Status::Forbidden));
    const auto bridge = head + "\"op\":\"prototype.bridge.create\",\"first\":\"" + room_id + "\",\"second\":\"" + region_id + "\"}";
    REQUIRE(dispatch(Role::Reader, bridge, backend) == expect(Status::Forbidden));
    REQUIRE(backend.calls() == 0 && backend.writes == 0);
    REQUIRE(dispatch(Role::Reader, topology, backend) == expect(Status::Ok, backend.topology_json));
    REQUIRE(dispatch(Role::Reader, revision, backend) == expect(Status::Ok, quoted(backend.stamp)));
    REQUIRE(backend.page_calls == 1 && backend.revision_calls == 1);
    REQUIRE(dispatch(Role::RoomEditor, check, backend) == expect(Status::Ok, "{\"eligible\":true}"));
    REQUIRE(backend.check_calls == 1 && backend.writes == 0);
    REQUIRE(dispatch(Role::RoomEditor, move, backend) == expect(Status::Ok, "{\"committed\":true}"));
    REQUIRE(backend.writes == 1 && backend.region == region_id);
    REQUIRE(dispatch(Role::RoomEditor, move, backend) == expect(Status::StaleRevision));
    REQUIRE(backend.writes == 1);
    const auto detach = proposal("room.region.set", backend.stamp, "null");
    backend.override_status = Status::StorageConflict;
    REQUIRE(dispatch(Role::RoomEditor, detach, backend) == expect(Status::StorageConflict));
    backend.override_status = Status::StorageError;
    REQUIRE(dispatch(Role::RoomEditor, detach, backend) == expect(Status::StorageError));
    REQUIRE(backend.writes == 1 && backend.region == region_id);
    backend.override_status = Status::Ok;
    REQUIRE(dispatch(Role::RoomEditor, detach, backend) == expect(Status::Ok, "{\"committed\":true}"));
    REQUIRE(backend.writes == 2 && !backend.region);
    REQUIRE(dispatch(Role::RoomEditor, "{\"v\":2,\"id\":\"" + request_id + "\",\"op\":\"future\"}", backend) ==
        expect(Status::UnsupportedVersion));
    const int prior_writes = backend.writes;
    REQUIRE(dispatch(Role::RoomEditor, bridge, backend) == expect(Status::Ok, "{\"room_uuid\":\"40000000-0000-4000-8000-000000000004\"}"));
    REQUIRE(backend.writes == prior_writes + 1);
    backend.override_status = Status::IdentityUnsealed;
    REQUIRE(dispatch(Role::Reader, topology, backend) == expect(Status::IdentityUnsealed));
    REQUIRE(dispatch(Role::Reader, revision, backend) == expect(Status::IdentityUnsealed));
    std::cout << "MULL v1 role gate, typed dispatch and stable result codes: passed\n";
}

void output_bounds()
{
    FakeBackend backend;
    backend.topology_json = "{" + std::string(max_response_bytes, ' ') + "}";
    REQUIRE(dispatch(Role::Reader, topology, backend) == expect(Status::ResponseLimit));
    backend.topology_json = "{\n}";
    REQUIRE(dispatch(Role::Reader, topology, backend) == expect(Status::ResponseLimit));
    backend.topology_json = "broken";
    REQUIRE(dispatch(Role::Reader, topology, backend) == expect(Status::InternalError));
    backend.bad_token = true;
    REQUIRE(dispatch(Role::RoomEditor, revision, backend) == expect(Status::InternalError));
    REQUIRE(response(request_id, Status::StorageError, "{\"private\":true}") == expect(Status::StorageError));
    const auto overhead = expect(Status::Ok, "").size();
    REQUIRE(response(request_id, Status::Ok, std::string(max_response_bytes - overhead, ' ')).size() == max_response_bytes);
    REQUIRE(response(request_id, Status::Ok, std::string(max_response_bytes - overhead + 1, ' ')) == expect(Status::ResponseLimit));
    std::cout << "MULL v1 bounded responses and error isolation: passed\n";
}
} // namespace

int main()
{
    strict_codec();
    permissions_and_results();
    output_bounds();
    std::cout << "MULL protocol: " << checks << " checks passed\n";
}
