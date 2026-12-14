#!/bin/bash
# Copies the repo (without build outputs) to the Windows PC (C:\gmx\phone\GMPhoneController).
# Usage: tools/sync_win.sh [script under tools/windows to run there with its arguments, e.g. "build.ps1" or "run_task.ps1"]
set -e
cd "$(dirname "$0")/../.."
TAR="$(cygpath -u "${TMP:-/tmp}")/gmphonecontroller_sync.tar"
tar cf "$TAR" --exclude=out --exclude=_dl --exclude=.git --exclude='*.zip' --exclude='*.dylib' --exclude='*.so' --exclude=iOSSourceFromMac GMPhoneController
ssh windowspc 'if not exist C:\gmx\phone mkdir C:\gmx\phone' >/dev/null 2>&1
scp -q "$TAR" windowspc:C:/gmx/phone/repo.tar 2>/dev/null; rm -f "$TAR"
ssh windowspc 'cd C:\gmx\phone && tar xf repo.tar' 2>/dev/null
[ -n "${1:-}" ] && ssh windowspc "powershell -NoProfile -ExecutionPolicy Bypass -File C:\gmx\phone\GMPhoneController\tools\windows\\$1" 2>/dev/null | tr -d '\r' \
  | grep -v '^\*\*\*\*\|^Windows PowerShell\|^Start time\|^Username\|^RunAs\|^Configuration\|^Machine\|^Host Application\|^Process ID\|^PS\|^BuildVersion\|^CLRVersion\|^WSManStack\|^SerializationVersion\|^Transcript\|^End time'
exit 0
