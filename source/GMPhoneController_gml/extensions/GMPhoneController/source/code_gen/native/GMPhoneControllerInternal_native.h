// ##### extgen :: Auto-generated file do not edit!! #####

#pragma once
#include <cstdint>
#include <string_view>
#include <vector>
#include <array>
#include <optional>
#include "core/GMExtWire.h"

namespace gm_consts
{
}


namespace gm_enums
{
    enum class PhoneControllerError : std::int32_t
    {
        Ok = 0,
        NotRunning = -1,
        AlreadyRunning = -2,
        InvalidArgument = -3,
        InvalidPlayer = -4,
        InvalidLayout = -5,
        InvalidControl = -6,
        ListenFailed = -7,
        FilesMissing = -8,
        NotConnected = -9,
        Unsupported = -10
    };

    enum class PhoneControllerAdapterKind : std::int32_t
    {
        Unknown = 0,
        Ethernet = 1,
        WiFi = 2,
        Cellular = 3,
        Virtual = 4
    };

}


namespace gm_structs
{
    struct PhoneControllerAdapter;

    struct PhoneControllerAdapter
    {
        std::string address;
        std::string name;
        std::int32_t kind;
        bool is_default;
        std::int32_t score;
    };

}

namespace gm::wire::codec
{
    template<>
    inline void writeValue<gm_structs::PhoneControllerAdapter>(gm::byteio::IByteWriter& _buf, const gm_structs::PhoneControllerAdapter& obj)
    {
        gm::wire::codec::writeValue(_buf, obj.address);
        gm::wire::codec::writeValue(_buf, obj.name);
        gm::wire::codec::writeValue(_buf, obj.kind);
        gm::wire::codec::writeValue(_buf, obj.is_default);
        gm::wire::codec::writeValue(_buf, obj.score);
    }

    template<>
    inline gm_structs::PhoneControllerAdapter readValue<gm_structs::PhoneControllerAdapter>(gm::byteio::BufferReader& _buf)
    {
        gm_structs::PhoneControllerAdapter obj;
        obj.address = gm::wire::codec::readValue<std::string>(_buf);
        obj.name = gm::wire::codec::readValue<std::string>(_buf);
        obj.kind = gm::wire::codec::readValue<std::int32_t>(_buf);
        obj.is_default = gm::wire::codec::readValue<bool>(_buf);
        obj.score = gm::wire::codec::readValue<std::int32_t>(_buf);
        return obj;
    }

}

namespace gm::wire::details
{
    template<>
    struct gm_struct_traits<gm_structs::PhoneControllerAdapter>
    {
        static constexpr bool is_gm_struct = true;
        static constexpr std::uint32_t codec_id = 0;
    };

}

std::vector<gm_structs::PhoneControllerAdapter> phonecontroller_get_adapters();
bool phonecontroller_port_is_free(std::int32_t port);
std::string phonecontroller_random_hex(std::int32_t bytes);
