// ##### extgen :: Auto-generated file do not edit!! #####

#include "GMPhoneControllerInternal_native.h"
#include "GMPhoneControllerInternal_exports.h"

using namespace gm_structs;
using namespace gm::wire::codec;

GMEXPORT double __EXT_NATIVE__phonecontroller_get_adapters(char* __ret_buffer, double __ret_buffer_length)
{
    auto&& __result = phonecontroller_get_adapters();
    gm::byteio::BufferWriter __bw{__ret_buffer, static_cast<size_t>(__ret_buffer_length)};

    // return: __result, type: struct PhoneControllerAdapter[]
    gm::wire::codec::writeValue(__bw, __result);
    return 0;
}

GMEXPORT double __EXT_NATIVE__phonecontroller_port_is_free(double port)
{
    auto&& __result = phonecontroller_port_is_free(static_cast<std::int32_t>(port));
    return static_cast<double>(__result);
}

GMEXPORT char* __EXT_NATIVE__phonecontroller_random_hex(double bytes)
{
    static std::string __result;
    __result = phonecontroller_random_hex(static_cast<std::int32_t>(bytes));
    return (char*)__result.c_str();
}

