package com.gamemaker.ExtensionCore.ExtBridge;
import java.lang.String;
import java.nio.ByteBuffer;
import ${YYAndroidPackageName}.GMExtUtils;

public final class GMPhoneControllerBridge {
    static {
        // this is the extension lib name
        System.loadLibrary("GMPhoneController");
        nativeRegister();
    }
    // this registers the native functions on the C++ layer
    private static native void nativeRegister();

    public static String __EXT_JAVA__GetExtensionOption(String extName, String optName)
    {
        return GMExtUtils.GetExtensionOption(extName, optName);
    }

    public static native double __EXT_JNI__phonecontroller_get_adapters(ByteBuffer __ret_buffer, double __ret_buffer_length);
    public static native double __EXT_JNI__phonecontroller_port_is_free(double port);
    public static native String __EXT_JNI__phonecontroller_random_hex(double bytes);
}