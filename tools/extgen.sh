#!/bin/bash
# Runs extgen on the Mac mini and brings the generated files back. Run after every change of spec.gmidl.
# It also brings ExtensionCore_api.gml, the same file GMuWebSockets uses (both come from the same extgen version).
set -e
cd "$(dirname "$0")/.."
X=source/GMPhoneController_gml/extensions/GMPhoneController
bash tools/sync_mac.sh "cd $X/source && ~/tools/extgen/extgen --config config.json && rm -rf out/build"
ssh macmini "cd ~/Github/GMPhoneController && tar cf - docs/extgen_docs.js source/GMPhoneController_gml/scripts/GMPhoneController_API source/GMPhoneController_gml/scripts/ExtensionCore_api $X/GMPhoneController.yy $X/injections $X/AndroidSource/Java $X/source/{code_gen,cmake,CMakeLists.txt,CMakePresets.json,extgen.schema.json,templates,.gitignore,.clang-format}" 2>/dev/null | tar xf -
