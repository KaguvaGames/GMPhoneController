package ${YYAndroidPackageName};
import static com.gamemaker.ExtensionCore.ExtBridge.GMPhoneControllerBridge.*;
import java.lang.String;
import java.nio.ByteBuffer;

public class GMPhoneControllerInternal extends RunnerSocial {
    public double __EXT_NATIVE__phonecontroller_get_adapters(ByteBuffer __ret_buffer, double __ret_buffer_length)
    {
        return __EXT_JNI__phonecontroller_get_adapters(__ret_buffer, __ret_buffer_length);
    }
    public double __EXT_NATIVE__phonecontroller_port_is_free(double port)
    {
        return __EXT_JNI__phonecontroller_port_is_free(port);
    }
    public String __EXT_NATIVE__phonecontroller_random_hex(double bytes)
    {
        return __EXT_JNI__phonecontroller_random_hex(bytes);
    }
}