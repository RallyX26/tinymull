/*! \file mull_protocol.h
 * \brief TinyMULL v1 bounded service request framing and capability dispatch.
 *
 * Transport independent. No socket, game commands, database or model access.
 */
#ifndef MULL_PROTOCOL_H
#define MULL_PROTOCOL_H

#include <array>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <optional>
#include <string>
#include <string_view>
#include <utility>

namespace mull_protocol
{
constexpr size_t max_request_bytes = 1024; // Excludes transport LF.
constexpr size_t max_response_bytes = 32768;
constexpr size_t max_revision_bytes = 131;
constexpr int max_topology_slots = 8;

// Set exclusively by the trusted server-side authentication adapter.
// A wire request cannot choose its own role.
enum class Role { None, Reader, RoomEditor };
enum class Operation { TopologyPage, RoomRevision, RegionCheck, RegionSet, BridgeCreate };
enum class Status
{
    Ok, InvalidRequest, UnsupportedVersion, Forbidden, IdentityUnsealed,
    InvalidPage, InvalidRoom, InvalidRegion, StaleRevision, UnsafeRoom,
    AssignmentForbidden, StorageConflict, StorageError, ResponseLimit,
    InternalError, NotImplemented
};

inline const char *status_name(Status status)
{
    switch (status)
    {
    case Status::Ok: return "ok";
    case Status::InvalidRequest: return "invalid_request";
    case Status::UnsupportedVersion: return "unsupported_version";
    case Status::Forbidden: return "forbidden";
    case Status::IdentityUnsealed: return "identity_unsealed";
    case Status::InvalidPage: return "invalid_page";
    case Status::InvalidRoom: return "invalid_room";
    case Status::InvalidRegion: return "invalid_region";
    case Status::StaleRevision: return "stale_revision";
    case Status::UnsafeRoom: return "unsafe_room";
    case Status::AssignmentForbidden: return "assignment_forbidden";
    case Status::StorageConflict: return "storage_conflict";
    case Status::StorageError: return "storage_error";
    case Status::ResponseLimit: return "response_limit";
    case Status::InternalError: return "internal_error";
    case Status::NotImplemented: return "not_implemented";
    }
    return "internal_error";
}

inline bool valid_uuid(std::string_view s)
{
    if (s.size() != 36) return false;
    for (size_t i = 0; i < s.size(); ++i)
    {
        const char c = s[i];
        if (i == 8 || i == 13 || i == 18 || i == 23)
        {
            if (c != '-') return false;
        }
        else if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')))
        {
            return false;
        }
    }
    return s[14] == '4' && (s[19] == '8' || s[19] == '9' ||
                           s[19] == 'a' || s[19] == 'b');
}

inline bool valid_revision(std::string_view s)
{
    if (s.empty() || s.size() > max_revision_bytes) return false;
    for (char c : s)
    {
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
              (c >= '0' && c <= '9') || c == '-' || c == '/' ||
              c == '_' || c == '.' || c == '~'))
        {
            return false;
        }
    }
    return true;
}

struct Proposal
{
    std::string room;
    std::string revision;
    std::optional<std::string> region; // nullopt means detach.
};

struct Request
{
    std::string id;
    Operation op = Operation::TopologyPage;
    int cursor = 0;
    int limit = 0;
    Proposal proposal;
    std::string first, second;
};

struct ParseResult
{
    Status status = Status::InvalidRequest;
    Request request;
};

namespace detail
{
// Deliberately a restricted flat JSON object, not a general JSON parser.
// All accepted v1 inputs are ASCII identifiers, decimal integers or null.
// Reject escapes, arrays, nested objects, duplicate/unknown fields and
// control bytes rather than interpreting an ambiguous representation.
enum Field { Version, Id, Op, Cursor, Limit, Room, Revision, Region, First, Second, FieldCount };
constexpr std::array<std::string_view, FieldCount> keys = {
    "v", "id", "op", "cursor", "limit", "room", "revision", "region", "first", "second"
};
enum class Kind { Missing, String, Number, Null };
struct Value
{
    Kind kind = Kind::Missing;
    std::string_view text;
    int number = 0;
};

class Reader
{
public:
    explicit Reader(std::string_view input) : m_input(input) {}

    bool object(std::array<Value, FieldCount> &fields, unsigned &mask)
    {
        if (!take('{')) return false;
        // No operation has an empty object, so require at least one field.
        for (;;)
        {
            std::string_view key;
            if (!string(key) || !take(':')) return false;
            size_t slot = 0;
            while (slot < keys.size() && keys[slot] != key) ++slot;
            if (slot == keys.size() || (mask & (1u << slot))) return false;
            if (!scalar(fields[slot])) return false;
            mask |= 1u << slot;
            if (take('}'))
            {
                whitespace();
                return m_pos == m_input.size();
            }
            if (!take(',')) return false;
        }
    }

private:
    std::string_view m_input;
    size_t m_pos = 0;

    void whitespace()
    {
        // The transport is LF-framed; no CR/LF, even as whitespace.
        while (m_pos < m_input.size() &&
               (m_input[m_pos] == ' ' || m_input[m_pos] == '\t'))
        {
            ++m_pos;
        }
    }

    bool take(char c)
    {
        whitespace();
        if (m_pos == m_input.size() || m_input[m_pos] != c) return false;
        ++m_pos;
        return true;
    }

    bool string(std::string_view &out)
    {
        if (!take('"')) return false;
        const size_t start = m_pos;
        while (m_pos < m_input.size())
        {
            const unsigned char c = static_cast<unsigned char>(m_input[m_pos++]);
            if (c == '"')
            {
                out = m_input.substr(start, m_pos - start - 1);
                return true;
            }
            if (c < 0x20 || c > 0x7e || c == '\\') return false;
        }
        return false;
    }

    bool scalar(Value &out)
    {
        whitespace();
        if (m_pos == m_input.size()) return false;
        const char c = m_input[m_pos];
        if (c == '"')
        {
            out.kind = Kind::String;
            return string(out.text);
        }
        if (m_input.substr(m_pos, 4) == "null")
        {
            m_pos += 4;
            out.kind = Kind::Null;
            return true;
        }
        if (c < '0' || c > '9') return false;
        int n = 0;
        const size_t start = m_pos;
        while (m_pos < m_input.size())
        {
            const char digit = m_input[m_pos];
            if (digit < '0' || digit > '9') break;
            if (n > (std::numeric_limits<int>::max() - (digit - '0')) / 10)
                return false;
            n = n * 10 + (digit - '0');
            ++m_pos;
        }
        if (c == '0' && m_pos != start + 1) return false;
        out.kind = Kind::Number;
        out.number = n;
        return true;
    }
};

constexpr unsigned bit(Field f) { return 1u << f; }
} // namespace detail

inline ParseResult parse(std::string_view input)
{
    using namespace detail;
    ParseResult result;
    if (input.empty() || input.size() > max_request_bytes) return result;
    std::array<Value, FieldCount> fields{};
    unsigned mask = 0;
    Reader reader(input);
    constexpr unsigned common = bit(Version) | bit(Id) | bit(Op);
    if (!reader.object(fields, mask) || (mask & common) != common ||
        fields[Version].kind != Kind::Number || fields[Id].kind != Kind::String ||
        fields[Op].kind != Kind::String || !valid_uuid(fields[Id].text))
    {
        return result;
    }

    if (fields[Version].number != 1)
    {
        result.status = Status::UnsupportedVersion;
        result.request.id.assign(fields[Id].text);
        return result;
    }

    Request request;
    request.id.assign(fields[Id].text);
    const auto op = fields[Op].text;
    if (op == "topology.page")
    {
        if (mask != (common | bit(Cursor) | bit(Limit)) ||
            fields[Cursor].kind != Kind::Number || fields[Limit].kind != Kind::Number ||
            fields[Limit].number < 1 || fields[Limit].number > max_topology_slots)
            return result;
        request.op = Operation::TopologyPage;
        request.cursor = fields[Cursor].number;
        request.limit = fields[Limit].number;
    }
    else if (op == "room.revision")
    {
        if (mask != (common | bit(Room)) || fields[Room].kind != Kind::String ||
            !valid_uuid(fields[Room].text))
            return result;
        request.op = Operation::RoomRevision;
        request.proposal.room.assign(fields[Room].text);
    }
    else if (op == "room.region.check" || op == "room.region.set")
    {
        if (mask != (common | bit(Room) | bit(Revision) | bit(Region)) ||
            fields[Room].kind != Kind::String || !valid_uuid(fields[Room].text) ||
            fields[Revision].kind != Kind::String || !valid_revision(fields[Revision].text) ||
            (fields[Region].kind != Kind::Null &&
             (fields[Region].kind != Kind::String || !valid_uuid(fields[Region].text))))
            return result;
        request.op = op == "room.region.check" ? Operation::RegionCheck : Operation::RegionSet;
        request.proposal.room.assign(fields[Room].text);
        request.proposal.revision.assign(fields[Revision].text);
        if (fields[Region].kind == Kind::String)
            request.proposal.region = std::string(fields[Region].text);
    }
    else if (op == "prototype.bridge.create")
    {
        if (mask != (common | bit(First) | bit(Second)) ||
            fields[First].kind != Kind::String || fields[Second].kind != Kind::String ||
            !valid_uuid(fields[First].text) || !valid_uuid(fields[Second].text) ||
            fields[First].text == fields[Second].text)
            return result;
        request.op = Operation::BridgeCreate;
        request.first.assign(fields[First].text);
        request.second.assign(fields[Second].text);
    }
    else
    {
        return result;
    }
    result.status = Status::Ok;
    result.request = std::move(request);
    return result;
}

// A backend is trusted in-process code and must own all native validation,
// mutation and serialization. It is never provided by a wire request.
struct ValueResult
{
    Status status = Status::InternalError;
    std::string value;
};

class Backend
{
public:
    virtual ~Backend() = default;
    virtual ValueResult topology_page(int cursor, int limit) = 0; // Native schema 2 object JSON.
    virtual ValueResult room_revision(const std::string &room) = 0; // Opaque token.
    virtual Status region_check(const Proposal &proposal) = 0;
    virtual Status region_set(const Proposal &proposal) = 0;
    virtual ValueResult bridge_create(const std::string &first, const std::string &second) = 0;
};

inline std::string response(std::string_view id, Status status,
                            std::string_view payload = "null")
{
    // Only trusted backend JSON and envelope-owned constants can be payloads.
    // The request ID is the sole reflected wire value, validated once more.
    if (status != Status::Ok) payload = "null";
    if (payload.size() > max_response_bytes ||
        payload.find_first_of("\r\n") != std::string_view::npos)
    {
        status = Status::ResponseLimit;
        payload = "null";
    }
    std::string out = "{\"v\":1,\"id\":";
    if (valid_uuid(id))
    {
        out += '"';
        out.append(id);
        out += '"';
    }
    else out += "null";
    out += ",\"status\":\"";
    out += status_name(status);
    out += "\",\"data\":";
    if (out.size() + payload.size() + 1 > max_response_bytes)
        return response(id, Status::ResponseLimit);
    out.append(payload);
    out += '}';
    return out;
}

inline std::string dispatch(Role role, std::string_view input, Backend &backend)
{
    // Unauthenticated or unknown principal: no parse oracle or backend call.
    if (role != Role::Reader && role != Role::RoomEditor)
        return response({}, Status::Forbidden);
    ParseResult parsed = parse(input);
    const Request &r = parsed.request;
    if (parsed.status != Status::Ok) return response(r.id, parsed.status);
    if ((r.op == Operation::RegionCheck || r.op == Operation::RegionSet || r.op == Operation::BridgeCreate) &&
        role != Role::RoomEditor)
        return response(r.id, Status::Forbidden);

    switch (r.op)
    {
    case Operation::TopologyPage:
    {
        const auto result = backend.topology_page(r.cursor, r.limit);
        if (result.status != Status::Ok) return response(r.id, result.status);
        if (result.value.size() < 2 || result.value.front() != '{' || result.value.back() != '}')
            return response(r.id, Status::InternalError);
        return response(r.id, Status::Ok, result.value);
    }
    case Operation::RoomRevision:
    {
        const auto result = backend.room_revision(r.proposal.room);
        if (result.status != Status::Ok) return response(r.id, result.status);
        if (!valid_revision(result.value)) return response(r.id, Status::InternalError);
        return response(r.id, Status::Ok, "\"" + result.value + "\"");
    }
    case Operation::RegionCheck:
        return response(r.id, backend.region_check(r.proposal), "{\"eligible\":true}");
    case Operation::RegionSet:
        // Fixed-size success reply: no oversized user-controlled response
        // following a committed mutation.
        return response(r.id, backend.region_set(r.proposal), "{\"committed\":true}");
    case Operation::BridgeCreate:
    {
        const auto result = backend.bridge_create(r.first, r.second);
        if (result.status != Status::Ok) return response(r.id, result.status);
        if (!valid_uuid(result.value)) return response(r.id, Status::InternalError);
        return response(r.id, Status::Ok, "{\"room_uuid\":\"" + result.value + "\"}");
    }
    }
    return response(r.id, Status::InternalError);
}

} // namespace mull_protocol
#endif
