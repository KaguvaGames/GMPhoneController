#!/bin/bash
# Run on the Mac: builds the universal dylib and the iOS xcframework (cmake / ninja on PATH or in ~/tools/bin).
export PATH="$HOME/tools/bin:$PATH"
cd "$(dirname "$0")/../../source/GMPhoneController_gml/extensions/GMPhoneController/source" || exit 1
cmake --preset macos-release > /tmp/gmphone_build.log 2>&1 && cmake --build --preset macos-release >> /tmp/gmphone_build.log 2>&1
grep -E "warning|error" /tmp/gmphone_build.log | head -20
lipo -info ../libGMPhoneController.dylib
[ "${1:-}" = ios ] || exit 0
rm -rf out/_xcbuild_ios out/build/ios-xcframework-native-release
cmake --preset ios-xcframework-native-release > /tmp/gmphone_ios.log 2>&1 && cmake --build out/build/ios-xcframework-native-release --config Release --target package_ios_xcframework >> /tmp/gmphone_ios.log 2>&1
grep -E "warning:|error" /tmp/gmphone_ios.log | grep -v "has no symbols" | sort -u | head -20
ls -la ../iOSSourceFromMac
