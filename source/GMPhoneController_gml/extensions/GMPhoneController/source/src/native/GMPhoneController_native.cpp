// GMPhoneController's native part: which address phones must open, is a port free, secure random numbers.
// Everything else is GML (scripts/GMPhoneController). Only called from the game's thread; no state, no threads.
#include "GMPhoneController_native.h"

#include <algorithm>
#include <cerrno>
#include <cstdint>
#include <cstring>
#include <exception>
#include <random>
#include <string>
#include <vector>

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#else
#include <arpa/inet.h>
#include <net/if.h>
#include <netinet/in.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>
#ifndef __ANDROID__
#include <ifaddrs.h>
#endif
#if defined(__APPLE__)
#include <TargetConditionals.h>
#if TARGET_OS_OSX
#include <net/if_media.h>
#endif
#endif
#endif

using namespace gm_structs;
using namespace gm_enums;

namespace
{
#ifdef _WIN32
using Socket = SOCKET;
constexpr Socket kNoSocket = INVALID_SOCKET;
void close_socket(Socket s) { closesocket(s); }
bool net_start()
{
    static const bool ok = [] { WSADATA d; return WSAStartup(MAKEWORD(2, 2), &d) == 0; }();
    return ok;
}
#else
using Socket = int;
constexpr Socket kNoSocket = -1;
void close_socket(Socket s) { ::close(s); }
bool net_start() { return true; }
#endif

constexpr std::int32_t K(PhoneControllerAdapterKind k) { return static_cast<std::int32_t>(k); }

std::string ip_text(const in_addr& a)
{
    char buf[INET_ADDRSTRLEN] = {0};
    return inet_ntop(AF_INET, &a, buf, sizeof(buf)) ? buf : "";
}

// The address the system would use to reach the internet. Connecting a UDP socket only picks a route: nothing is sent
std::string default_address()
{
    if (!net_start()) return "";
    Socket s = ::socket(AF_INET, SOCK_DGRAM, 0);
    if (s == kNoSocket) return "";
    sockaddr_in to{};
    to.sin_family = AF_INET;
    to.sin_port = htons(9);
    inet_pton(AF_INET, "203.0.113.1", &to.sin_addr);   // documentation address (RFC 5737): never a real machine
    std::string out;
    if (::connect(s, reinterpret_cast<sockaddr*>(&to), sizeof(to)) == 0)
    {
        sockaddr_in me{};
        socklen_t len = sizeof(me);
        if (::getsockname(s, reinterpret_cast<sockaddr*>(&me), &len) == 0 && me.sin_addr.s_addr != 0) out = ip_text(me.sin_addr);
    }
    close_socket(s);
    return out;
}

bool starts_with_any(const std::string& s, std::initializer_list<const char*> list)
{
    for (const char* p : list)
        if (s.rfind(p, 0) == 0) return true;
    return false;
}

// 0 to 100: how likely it is that phones in the room reach this address
std::int32_t score_of(const PhoneControllerAdapter& a, bool has_gateway)
{
    if (a.address.rfind("169.254.", 0) == 0) return 1;                    // no DHCP answer
    if (a.kind == K(PhoneControllerAdapterKind::Virtual)) return a.is_default ? 10 : 5;
    if (a.kind == K(PhoneControllerAdapterKind::Cellular)) return 3;      // phones on mobile data cannot see each other
    return 50 + (has_gateway ? 30 : 0) + (a.is_default ? 20 : 0);
}

#ifdef _WIN32

std::string utf8(const wchar_t* w)
{
    if (!w) return "";
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
    if (n <= 1) return "";
    std::string s(static_cast<std::size_t>(n), '\0');
    WideCharToMultiByte(CP_UTF8, 0, w, -1, s.data(), n, nullptr, nullptr);
    s.resize(static_cast<std::size_t>(n) - 1);
    return s;
}

bool looks_virtual(const IP_ADAPTER_ADDRESSES* a)
{
    std::string d = utf8(a->Description) + " " + utf8(a->FriendlyName);
    std::transform(d.begin(), d.end(), d.begin(), [](unsigned char c) { return c < 128 ? static_cast<char>(tolower(c)) : static_cast<char>(c); });
    for (const char* w : {"virtual", "vmware", "hyper-v", "vethernet", "wsl", "docker", "tap-", "tunnel", "wintun", "wireguard",
                          "openvpn", "vpn", "tailscale", "zerotier", "hamachi", "npcap", "radmin"})
        // "Microsoft Wi-Fi Direct Virtual Adapter" is how Windows' own mobile hotspot shows up: phones do reach that one
        if (d.find(w) != std::string::npos && d.find("wi-fi direct") == std::string::npos) return true;
    return false;
}

std::vector<PhoneControllerAdapter> list_adapters()
{
    std::vector<PhoneControllerAdapter> out;
    const ULONG flags = GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER | GAA_FLAG_INCLUDE_GATEWAYS;
    std::vector<std::uint64_t> buf(2048);   // 16 KB, aligned for the structs inside
    ULONG rc = ERROR_BUFFER_OVERFLOW;
    for (int tries = 0; tries < 4 && rc == ERROR_BUFFER_OVERFLOW; tries++)
    {
        ULONG size = static_cast<ULONG>(buf.size() * sizeof(std::uint64_t));
        rc = GetAdaptersAddresses(AF_INET, flags, nullptr, reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buf.data()), &size);
        if (rc == ERROR_BUFFER_OVERFLOW) buf.resize(size / sizeof(std::uint64_t) + 64);
    }
    if (rc != NO_ERROR) return out;

    const std::string def = default_address();
    for (auto* a = reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buf.data()); a; a = a->Next)
    {
        if (a->OperStatus != IfOperStatusUp || a->IfType == IF_TYPE_SOFTWARE_LOOPBACK) continue;
        for (auto* u = a->FirstUnicastAddress; u; u = u->Next)
        {
            if (!u->Address.lpSockaddr || u->Address.lpSockaddr->sa_family != AF_INET) continue;
            PhoneControllerAdapter p{};
            p.address = ip_text(reinterpret_cast<sockaddr_in*>(u->Address.lpSockaddr)->sin_addr);
            p.name = utf8(a->FriendlyName);
            p.is_default = p.address == def;
            if (a->IfType == IF_TYPE_TUNNEL || a->IfType == IF_TYPE_PPP || looks_virtual(a)) p.kind = K(PhoneControllerAdapterKind::Virtual);
            else if (a->IfType == IF_TYPE_IEEE80211) p.kind = K(PhoneControllerAdapterKind::WiFi);
            else if (a->IfType == IF_TYPE_WWANPP || a->IfType == IF_TYPE_WWANPP2) p.kind = K(PhoneControllerAdapterKind::Cellular);
            else if (a->IfType == IF_TYPE_ETHERNET_CSMACD) p.kind = K(PhoneControllerAdapterKind::Ethernet);
            p.score = score_of(p, a->FirstGatewayAddress != nullptr);
            out.push_back(std::move(p));
        }
    }
    return out;
}

#else

PhoneControllerAdapterKind kind_of(const std::string& name)
{
#if defined(__APPLE__)
    if (starts_with_any(name, {"pdp_ip"})) return PhoneControllerAdapterKind::Cellular;
    if (starts_with_any(name, {"utun", "ipsec", "ppp", "vmnet", "vboxnet", "feth", "tap", "tun"})) return PhoneControllerAdapterKind::Virtual;
#if TARGET_OS_OSX
    if (starts_with_any(name, {"en"}))
    {
        PhoneControllerAdapterKind k = PhoneControllerAdapterKind::Ethernet;
        int s = ::socket(AF_INET, SOCK_DGRAM, 0);
        if (s >= 0)
        {
            ifmediareq m{};
            std::strncpy(m.ifm_name, name.c_str(), sizeof(m.ifm_name) - 1);
            if (::ioctl(s, SIOCGIFMEDIA, &m) == 0 && IFM_TYPE(m.ifm_current) == IFM_IEEE80211) k = PhoneControllerAdapterKind::WiFi;
            ::close(s);
        }
        return k;
    }
#else
    if (name == "en0") return PhoneControllerAdapterKind::WiFi;
    if (starts_with_any(name, {"en"})) return PhoneControllerAdapterKind::Ethernet;
#endif
    return PhoneControllerAdapterKind::Unknown;   // "bridge100" is a Mac or iPhone sharing its connection: phones reach it
#else
    if (starts_with_any(name, {"docker", "br-", "veth", "virbr", "vbox", "vmnet", "tun", "tap", "wg", "tailscale", "zt", "lxc", "lxd", "cni", "flannel", "dummy"}))
        return PhoneControllerAdapterKind::Virtual;
    if (starts_with_any(name, {"rmnet", "ccmni", "wwan", "wwp", "ppp", "pdp"})) return PhoneControllerAdapterKind::Cellular;
    if (starts_with_any(name, {"wl", "ap", "swlan"})) return PhoneControllerAdapterKind::WiFi;
    if (starts_with_any(name, {"en", "eth"})) return PhoneControllerAdapterKind::Ethernet;
    return PhoneControllerAdapterKind::Unknown;
#endif
}

std::vector<PhoneControllerAdapter> list_adapters()
{
    std::vector<PhoneControllerAdapter> out;
    const std::string def = default_address();
    auto add = [&](const char* name, const in_addr& addr) {
        PhoneControllerAdapter p{};
        p.address = ip_text(addr);
        p.name = name;
        p.kind = K(kind_of(p.name));
        p.is_default = p.address == def;
        p.score = score_of(p, p.is_default);
        out.push_back(std::move(p));
    };
#ifdef __ANDROID__
    // getifaddrs needs Android 7; this works on every version and also lists only IPv4
    int s = ::socket(AF_INET, SOCK_DGRAM, 0);
    if (s < 0) return out;
    ifreq reqs[64];
    ifconf conf{};
    conf.ifc_len = sizeof(reqs);
    conf.ifc_req = reqs;
    if (::ioctl(s, SIOCGIFCONF, &conf) == 0)
    {
        const int n = conf.ifc_len / static_cast<int>(sizeof(ifreq));
        for (int i = 0; i < n; i++)
        {
            if (reqs[i].ifr_addr.sa_family != AF_INET) continue;
            const in_addr addr = reinterpret_cast<sockaddr_in*>(&reqs[i].ifr_addr)->sin_addr;
            ifreq f = reqs[i];
            if (::ioctl(s, SIOCGIFFLAGS, &f) != 0 || !(f.ifr_flags & IFF_UP) || (f.ifr_flags & IFF_LOOPBACK)) continue;
            add(reqs[i].ifr_name, addr);
        }
    }
    ::close(s);
#else
    ifaddrs* all = nullptr;
    if (::getifaddrs(&all) != 0) return out;
    for (ifaddrs* a = all; a; a = a->ifa_next)
    {
        if (!a->ifa_addr || a->ifa_addr->sa_family != AF_INET) continue;
        if (!(a->ifa_flags & IFF_UP) || !(a->ifa_flags & IFF_RUNNING) || (a->ifa_flags & IFF_LOOPBACK)) continue;
        add(a->ifa_name, reinterpret_cast<sockaddr_in*>(a->ifa_addr)->sin_addr);
    }
    ::freeifaddrs(all);
#endif
    return out;
}

#endif

// Can the port be bound without sharing it? Binds and closes; never listens
bool can_bind(int family, const void* addr, socklen_t len)
{
    Socket s = ::socket(family, SOCK_STREAM, 0);
    if (s == kNoSocket) return true;   // no IPv6 on this machine: nothing can be in the way there
    int on = 1;
#ifdef _WIN32
    ::setsockopt(s, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, reinterpret_cast<const char*>(&on), sizeof(on));
    const int in_use = WSAEADDRINUSE, denied = WSAEACCES;
#else
    ::setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on));   // old connections still closing do not count
    const int in_use = EADDRINUSE, denied = EACCES;
#endif
    if (family == AF_INET6)
    {
        int v6only = 0;
        ::setsockopt(s, IPPROTO_IPV6, IPV6_V6ONLY, reinterpret_cast<const char*>(&v6only), sizeof(v6only));
    }
    bool ok = ::bind(s, static_cast<const sockaddr*>(addr), len) == 0;
    if (!ok)
    {
#ifdef _WIN32
        const int e = WSAGetLastError();
#else
        const int e = errno;
#endif
        ok = e != in_use && e != denied;   // anything else (no IPv6 address family) says nothing about the port
    }
    close_socket(s);
    return ok;
}
}  // namespace

std::vector<PhoneControllerAdapter> phonecontroller_get_adapters()
{
    std::vector<PhoneControllerAdapter> list = list_adapters();
    std::stable_sort(list.begin(), list.end(), [](const auto& a, const auto& b) { return a.score > b.score; });
    if (list.size() > 32) list.resize(32);
    return list;
}

bool phonecontroller_port_is_free(std::int32_t port)
{
    if (port < 1 || port > 65535 || !net_start()) return false;
    sockaddr_in a{};
    a.sin_family = AF_INET;
    a.sin_port = htons(static_cast<std::uint16_t>(port));
    a.sin_addr.s_addr = htonl(INADDR_ANY);
    if (!can_bind(AF_INET, &a, sizeof(a))) return false;
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (!can_bind(AF_INET, &a, sizeof(a))) return false;
    sockaddr_in6 b{};
    b.sin6_family = AF_INET6;
    b.sin6_port = htons(static_cast<std::uint16_t>(port));
    b.sin6_addr = in6addr_any;
    return can_bind(AF_INET6, &b, sizeof(b));
}

std::string phonecontroller_random_hex(std::int32_t bytes)
{
    if (bytes < 1 || bytes > 64) return "";
    static const char* kHex = "0123456789abcdef";
    std::string out;
    try
    {
        std::random_device rd;   // the system's secure generator on every platform we build for
        for (std::int32_t i = 0; i < bytes; i++)
        {
            const unsigned v = rd() & 0xFFu;
            out += kHex[v >> 4];
            out += kHex[v & 15];
        }
    }
    catch (const std::exception&)
    {
        return "";
    }
    return out;
}
