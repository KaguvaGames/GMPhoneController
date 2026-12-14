// ##### extgen :: Auto-generated file do not edit!! #####

// #####################################################################
// # Macros
// #####################################################################

// #####################################################################
// # Enums
// #####################################################################

enum PhoneControllerError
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
}

enum PhoneControllerAdapterKind
{
    Unknown = 0,
    Ethernet = 1,
    WiFi = 2,
    Cellular = 3,
    Virtual = 4
}

// #####################################################################
// # Constructors
// #####################################################################

/**
 * @returns {Struct.PhoneControllerAdapter}
 */
function PhoneControllerAdapter() constructor
{
    /**
     * Internally generated hash for quick validation
     * @ignore
     */
    static __uid = 1883867402;

    self.address = undefined;
    self.name = undefined;
    self.kind = undefined;
    self.is_default = undefined;
    self.score = undefined;

}

// #####################################################################
// # Codecs
// #####################################################################

/**
 * @func __PhoneControllerAdapter_encode(_inst, _buffer, _offset, _where)
 * @param {Struct.PhoneControllerAdapter} _inst
 * @param {Id.Buffer} _buffer
 * @param {Real} _offset
 * @param {String} _where
 * @ignore
 */
function __PhoneControllerAdapter_encode(_inst, _buffer, _offset, _where = _GMFUNCTION_)
{
    buffer_seek(_buffer, buffer_seek_start, _offset);
    with (_inst)
    {
        // field: address, type: String
        if (!is_string(self.address)) show_error($"{_where} :: self.address expected string", true);
        buffer_write(_buffer, buffer_u32, string_byte_length(self.address));
        buffer_write(_buffer, buffer_string, self.address);

        // field: name, type: String
        if (!is_string(self.name)) show_error($"{_where} :: self.name expected string", true);
        buffer_write(_buffer, buffer_u32, string_byte_length(self.name));
        buffer_write(_buffer, buffer_string, self.name);

        // field: kind, type: Int32
        if (!is_numeric(self.kind)) show_error($"{_where} :: self.kind expected number", true);
        buffer_write(_buffer, buffer_s32, self.kind);

        // field: is_default, type: Bool
        if (!is_bool(self.is_default)) show_error($"{_where} :: self.is_default expected bool", true);
        buffer_write(_buffer, buffer_bool, self.is_default);

        // field: score, type: Int32
        if (!is_numeric(self.score)) show_error($"{_where} :: self.score expected number", true);
        buffer_write(_buffer, buffer_s32, self.score);

    }
}

/**
 * @func __PhoneControllerAdapter_decode(_buffer, _offset)
 * @param {Id.Buffer} _buffer
 * @param {Real} _offset
 * @returns {Struct.PhoneControllerAdapter}
 * @ignore
 */
function __PhoneControllerAdapter_decode(_buffer, _offset)
{
    buffer_seek(_buffer, buffer_seek_start, _offset);

    var _inst = new PhoneControllerAdapter();
    with (_inst)
    {
        // field: address, type: String
        buffer_read(_buffer, buffer_u32);
        self.address = buffer_read(_buffer, buffer_string);

        // field: name, type: String
        buffer_read(_buffer, buffer_u32);
        self.name = buffer_read(_buffer, buffer_string);

        // field: kind, type: Int32
        self.kind = buffer_read(_buffer, buffer_s32);

        // field: is_default, type: Bool
        self.is_default = bool(buffer_read(_buffer, buffer_bool));

        // field: score, type: Int32
        self.score = buffer_read(_buffer, buffer_s32);

    }

    return _inst;
}

// #####################################################################
// # Functions
// #####################################################################

/**
 * @returns {Array[Struct.PhoneControllerAdapter]}
 */
function phonecontroller_get_adapters()
{
    var __available__ = __GMPhoneController_is_available();
    if (!__available__) return;

    var __ret_buffer__ = __ext_core_get_ret_buffer();

    var __return_value__ = __phonecontroller_get_adapters(buffer_get_address(__ret_buffer__), buffer_get_size(__ret_buffer__));

    var __result__ = undefined;
    var __length__ = buffer_read(__ret_buffer__, buffer_u32);
    __result__ = array_create(__length__);
    for (var _i = 0; _i < __length__; ++_i)
    {
        __result__[_i] = __PhoneControllerAdapter_decode(__ret_buffer__, buffer_tell(__ret_buffer__));
    }
    return __result__;
}

// Skipping function phonecontroller_port_is_free (no wrapper is required)


// Skipping function phonecontroller_random_hex (no wrapper is required)


/// @ignore
function __GMPhoneController_get_decoders()
{
    static __decoders__ = [
        __PhoneControllerAdapter_decode
    ];
    return __decoders__;
}
/// @ignore
function __GMPhoneController_is_available()
{
    static __available__ = extension_exists("GMPhoneController");
    return __available__;
}
// #####################################################################
// # Exports
// #####################################################################

#export PhoneControllerError, PhoneControllerAdapterKind, PhoneControllerAdapter, phonecontroller_get_adapters
