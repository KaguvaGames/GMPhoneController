# Build the GMPhoneController demo with Igor on Windows and run the demo's unattended autotest.
# Run it inside the logged-in desktop session (run_task.ps1 does that from SSH). Output: <Work>\out.
#   powershell -ExecutionPolicy Bypass -File tools\windows\run_windows.ps1 [-Work C:\gmx\phone\work] [-Project <folder of GMPhoneController.yyp>] [-Serve]
# -Serve opens the controller test room instead, for tools/web/test_page.mjs (it runs until that test says "quit", or -Seconds).
param(
    [string]$Work = 'C:\gmx\phone\work',
    [string]$Project = '',
    [switch]$Serve,
    [int]$Seconds = 180,
    [switch]$NoAutotest
)
$ErrorActionPreference = 'Continue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
if (-not $Project) { $Project = "$repo\source\GMPhoneController_gml" }
$out = "$Work\out"
New-Item -ItemType Directory -Force $Work, $out | Out-Null
Get-ChildItem $out -File -ErrorAction SilentlyContinue | Remove-Item -Force

# --- demo with Igor (a fresh cache every run: a cached build can run stale GML) ---
$rtRoot = 'C:\ProgramData\GameMakerStudio2\Cache\runtimes'
$rt = (Get-ChildItem $rtRoot -Directory -Filter 'runtime-*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
$igor = Join-Path $rt 'bin\igor\windows\x64\Igor.exe'
$runner = Join-Path $rt 'windows\x64\Runner.exe'
$uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
"runtime: $rt"
$copy = "$Work\project"
Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", "$Work\bin", $copy -ErrorAction SilentlyContinue
robocopy $Project $copy /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
$bin = "$Work\bin"
New-Item -ItemType Directory -Force $bin | Out-Null
Push-Location $Work
& $igor -j=8 "--project=$copy\GMPhoneController.yyp" "--rp=$rt" "--uf=$($uf.FullName)" "--cache=$Work\cache" "--temp=$Work\temp" "--of=$bin\game.win" "--tf=$Work\game.zip" -r=VM -- windows PackageZip *> "$out\igor.log"
Pop-Location
if (-not (Test-Path "$Work\game.zip")) { 'COMPILE FAILED'; Select-String -Path "$out\igor.log" -Pattern 'error' | Select-Object -First 30 | ForEach-Object { $_.Line }; Get-Content "$out\igor.log" -Tail 25; exit 1 }
'build ok'
Expand-Archive "$Work\game.zip" -DestinationPath $bin -Force
Get-ChildItem $bin -Filter *.dll | ForEach-Object { "  bin: $($_.Name) $($_.Length)" }

# --- run ---
$save = Join-Path $env:LOCALAPPDATA 'GMPhoneController'
Get-ChildItem $save -Filter 'gmphone_autotest_*' -ErrorAction SilentlyContinue | Remove-Item -Force
$runArgs = "-game `"$bin\data.win`" -debugoutput `"$out\runner.log`""
if ($Serve) { $env:GMPHONE_SERVE = '1' }
elseif (-not $NoAutotest) { $env:GMPHONE_AUTOTEST = '1'; $runArgs += ' -phone_autotest' }
$p = Start-Process -FilePath $runner -ArgumentList $runArgs -WorkingDirectory $bin -PassThru
if (-not $p.WaitForExit($Seconds * 1000)) { $p.Kill(); 'TIMEOUT' }
"exit code: $($p.ExitCode)"
Get-ChildItem $save -Filter 'gmphone_autotest_*' -ErrorAction SilentlyContinue | Copy-Item -Destination $out
'---- runner log (filtered)'
Select-String -Path "$out\runner.log" -Pattern 'ERROR|exception|unhandled|FAIL' | ForEach-Object { $_.Line } | Select-Object -First 40
'---- autotest log'
if (Test-Path "$out\gmphone_autotest_log.txt") { Get-Content "$out\gmphone_autotest_log.txt" } else { '(none)' }
