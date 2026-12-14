/**
 * @function_partial phonecontroller_get_adapters
 * @returns {Array[Struct.PhoneControllerAdapter]}
 * @function_end
 */

/**
 * @function_partial phonecontroller_port_is_free
 * @param {Real} port
 * @returns {Bool}
 * @function_end
 */

/**
 * @function_partial phonecontroller_random_hex
 * @param {Real} bytes
 * @returns {String}
 * @function_end
 */

/**
 * @struct_partial PhoneControllerAdapter
 * @member {String} address
 * @member {String} name
 * @member {Real} kind
 * @member {Bool} is_default
 * @member {Real} score
 * @struct_end
 */

/**
 * @enum_partial PhoneControllerError
 * @member Ok
 * @member NotRunning
 * @member AlreadyRunning
 * @member InvalidArgument
 * @member InvalidPlayer
 * @member InvalidLayout
 * @member InvalidControl
 * @member ListenFailed
 * @member FilesMissing
 * @member NotConnected
 * @member Unsupported
 * @enum_end
 */

/**
 * @enum_partial PhoneControllerAdapterKind
 * @member Unknown
 * @member Ethernet
 * @member WiFi
 * @member Cellular
 * @member Virtual
 * @enum_end
 */

