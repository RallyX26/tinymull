// Optional local service, read-only by default. Called only from the engine thread.
#ifndef MULL_IPC_H
#define MULL_IPC_H
#include "mull_protocol.h"
#include <cstdlib>

#if defined(__linux__)
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <fcntl.h>
#include <unistd.h>
#include <chrono>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <string>

mull_protocol::ValueResult mull_native_topology(int, int, bool);

namespace mull_ipc {
using namespace mull_protocol;
class NativeReader final : public Backend {
public:
    ValueResult topology_page(int cursor, int limit) override {
        return mull_native_topology(cursor, limit, true);
    }
    ValueResult room_revision(const std::string &uuid) override {
        if (mull_identity_coverage() != MullIdentityCoverage::Sealed)
            return {Status::IdentityUnsealed, {}};
        dbref obj = mull_identity_lookup(reinterpret_cast<const UTF8 *>(uuid.data()), uuid.size());
        UTF8 token[MULL_ROOM_REVISION_SIZE];
        if (!mull_room_revision(obj, token)) return {Status::InvalidRoom, {}};
        return {Status::Ok, reinterpret_cast<const char *>(token)};
    }
    Status region_check(const Proposal &) override { return Status::Forbidden; }
    Status region_set(const Proposal &) override { return Status::Forbidden; }
    ValueResult bridge_create(const std::string &first, const std::string &second) override {
        if (mull_identity_coverage() != MullIdentityCoverage::Sealed)
            return {Status::IdentityUnsealed, {}};
        dbref a = mull_identity_lookup(reinterpret_cast<const UTF8 *>(first.data()), first.size());
        dbref b = mull_identity_lookup(reinterpret_cast<const UTF8 *>(second.data()), second.size());
        dbref result = NOTHING;
        if (!mull_build_test_bridge(a, b, result)) return {Status::AssignmentForbidden, {}};
        size_t length = 0;
        const UTF8 *id = atr_get_raw_LEN(result, A_MULL_IDENTITY, &length);
        if (!mull_identity_valid(id, length)) std::abort();
        return {Status::Ok, std::string(reinterpret_cast<const char *>(id), length)};
    }
};

static int listener = -1, client = -1;
static std::string socket_path, input, output;
static size_t written = 0;
static dev_t socket_device = 0;
static ino_t socket_inode = 0;
static std::chrono::steady_clock::time_point deadline;
static NativeReader backend;
static Role role = Role::Reader;

static void close_client() {
    if (client >= 0) close(client);
    client = -1; input.clear(); output.clear(); written = 0;
}
static void shutdown() {
    close_client();
    if (listener >= 0) close(listener);
    listener = -1;
    struct stat st{};
    if (!socket_path.empty() && lstat(socket_path.c_str(), &st) == 0 &&
        S_ISSOCK(st.st_mode) && st.st_dev == socket_device && st.st_ino == socket_inode)
        unlink(socket_path.c_str());
    socket_path.clear();
}
static bool start() {
    const char *configured = std::getenv("MULL_READ_SOCKET");
    if (!configured || !*configured) return true;
    const char *writes = std::getenv("MULL_ENABLE_DIRECTOR_WRITES");
    const char *prototype = std::getenv("MULL_ENABLE_BATCH_PROTOTYPE");
    role = writes && prototype && strcmp(writes, "1") == 0 && strcmp(prototype, "1") == 0
        ? Role::RoomEditor : Role::Reader;
    std::string path(configured);
    const auto slash = path.rfind('/');
    if (path.empty() || path[0] != '/' || slash == std::string::npos ||
        slash == 0 || slash == path.size()-1 || path.size() >= sizeof(sockaddr_un::sun_path))
        return false;
    const std::string dir = path.substr(0, slash);
    char *resolved = realpath(dir.c_str(), nullptr);
    if (!resolved) return false;
    const bool canonical = dir == resolved;
    free(resolved);
    struct stat parent{}, existing{};
    if (!canonical || lstat(dir.c_str(), &parent) != 0 || !S_ISDIR(parent.st_mode) ||
        parent.st_uid != geteuid() || (parent.st_mode & 0077) ||
        lstat(path.c_str(), &existing) == 0 || errno != ENOENT)
        return false;
    listener = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (listener < 0) return false;
    sockaddr_un address{};
    address.sun_family = AF_UNIX;
    std::memcpy(address.sun_path, path.c_str(), path.size()+1);
    // Private parent already excludes other users; explicit chmod also limits
    // the socket if the operator later changes the directory permissions.
    if (bind(listener, reinterpret_cast<sockaddr *>(&address), sizeof(address)) != 0) {
        shutdown(); return false;
    }
    struct stat created{};
    if (lstat(path.c_str(), &created) != 0 || !S_ISSOCK(created.st_mode)) {
        shutdown(); return false;
    }
    socket_path = path; socket_device = created.st_dev; socket_inode = created.st_ino;
    if (chmod(path.c_str(), 0600) != 0 || listen(listener, 8) != 0) {
        shutdown(); return false;
    }
    return true;
}
static void tick() {
    if (listener < 0) return;
    const auto now = std::chrono::steady_clock::now();
    if (client >= 0 && now >= deadline) close_client();
    if (client < 0) {
        int fd = accept4(listener, nullptr, nullptr, SOCK_NONBLOCK | SOCK_CLOEXEC);
        if (fd < 0) return;
        ucred peer{}; socklen_t len = sizeof(peer);
        if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &peer, &len) != 0 ||
            len != sizeof(peer) || peer.uid != geteuid()) { close(fd); return; }
        client = fd; deadline = now + std::chrono::seconds(15);
    }
    if (output.empty()) {
        char buf[1025];
        const ssize_t n = recv(client, buf, sizeof(buf), 0);
        if (n == 0) { close_client(); return; }
        if (n < 0) { if (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) close_client(); return; }
        for (ssize_t i = 0; i < n; ++i) {
            if (buf[i] == '\n') {
                // One frame per connection; never execute pipelined bytes.
                if (i != n-1) { close_client(); return; }
                output = dispatch(role, input, backend) + "\n";
                break;
            }
            if (input.size() == max_request_bytes) { close_client(); return; }
            input.push_back(buf[i]);
        }
    }
    if (!output.empty()) {
        ssize_t n = send(client, output.data() + written, output.size() - written, MSG_NOSIGNAL);
        if (n > 0) written += static_cast<size_t>(n);
        else if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) { close_client(); return; }
        if (written == output.size()) close_client();
    }
}
static void scheduled(void *, int) {
    tick();
    if (listener >= 0) {
        CLinearTimeAbsolute now; now.GetUTC();
        CLinearTimeDelta interval; interval.SetSeconds(1);
        scheduler.DeferTask(now + interval, PRIORITY_SYSTEM, scheduled, nullptr, 0);
    }
}
static bool startup() {
    if (!start()) return false;
    if (listener >= 0) scheduled(nullptr, 0);
    return true;
}
} // namespace mull_ipc
#else
namespace mull_ipc {
static bool startup() { return std::getenv("MULL_READ_SOCKET") == nullptr; }
static void shutdown() {}
}
#endif
#endif
