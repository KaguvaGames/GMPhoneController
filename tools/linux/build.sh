#!/bin/bash
# Builds libGMPhoneController.so on the Ubuntu VM inside the 22.04 area ("jammy", so that it also loads on 22.04) and
# brings it back. Laptop: bash tools/linux/build.sh
set -e
cd "$(dirname "$0")/../.."
X=source/GMPhoneController_gml/extensions/GMPhoneController
tar cf - --exclude=out $X/source | ssh ubuntuvm 'mkdir -p ~/Github/GMPhoneController && cd ~/Github/GMPhoneController && tar xf -' 2>/dev/null
ssh ubuntuvm "cat > ~/Github/GMPhoneController/_build.sh" 2>/dev/null <<S
cd ~/Github/GMPhoneController/$X/source && jammy cmake --preset linux-clang-x64-release </dev/null >/dev/null && jammy cmake --build --preset linux-clang-x64-release </dev/null
S
ssh ubuntuvm 'bash ~/Github/GMPhoneController/_build.sh' 2>&1 | grep -iE 'error|warning|FAILED|Linking' || true
scp -q ubuntuvm:Github/GMPhoneController/$X/libGMPhoneController.so $X/ 2>/dev/null
ls -la $X/*.so
