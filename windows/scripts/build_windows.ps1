$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$HookSrc = Join-Path $Root "ZoneShiftHook"
$HookBuild = Join-Path $Root "build\hook"
$AppProj = Join-Path $Root "ZoneShift.Windows\ZoneShift.Windows.csproj"
$DistDir = Join-Path $Root "build\ZoneShift-Windows-x64"
$ZipPath = Join-Path $Root "build\ZoneShift-Windows-x64.zip"

Write-Host "==> 1/4 Building ZoneShiftHook.dll (C++20 x64 Release)..."
cmake -S $HookSrc -B $HookBuild -A x64
if ($LASTEXITCODE -ne 0) { throw "CMake configure failed!" }
cmake --build $HookBuild --config Release
if ($LASTEXITCODE -ne 0) { throw "CMake build failed!" }

Write-Host "==> 2/4 Running automated Win32 timezone injection verification..."
$VerifyExe = Join-Path $HookBuild "Release\tz_verify.exe"
$InjectExe = Join-Path $HookBuild "Release\tz_inject_test.exe"
$HookDll   = Join-Path $HookBuild "Release\ZoneShiftHook.dll"

$BaseOut = (& $VerifyExe) -join "`n"
$NyOut   = (& $InjectExe $VerifyExe $HookDll "Eastern Standard Time") -join "`n"
$NyCode  = $LASTEXITCODE
$EuOut   = (& $InjectExe $VerifyExe $HookDll "W. Europe Standard Time") -join "`n"
$EuCode  = $LASTEXITCODE
$IrOut   = (& $InjectExe $VerifyExe $HookDll "Iran Standard Time") -join "`n"
$IrCode  = $LASTEXITCODE
$AeOut   = (& $InjectExe $VerifyExe $HookDll "Arabian Standard Time") -join "`n"
$AeCode  = $LASTEXITCODE

Write-Host "    System : $BaseOut"
Write-Host "    US East (exit=$NyCode): $NyOut"
Write-Host "    Europe  (exit=$EuCode): $EuOut"
Write-Host "    Tehran  (exit=$IrCode): $IrOut"
Write-Host "    Dubai   (exit=$AeCode): $AeOut"

if ($NyCode -ne 0 -or $NyOut -notmatch "TZ_KEY=Eastern Standard Time")   { throw "US Eastern hook verification failed!" }
if ($EuCode -ne 0 -or $EuOut -notmatch "TZ_KEY=W\. Europe Standard Time") { throw "Europe hook verification failed!" }
if ($IrCode -ne 0 -or $IrOut -notmatch "TZ_KEY=Iran Standard Time")      { throw "Iran Standard Time hook verification failed!" }
if ($AeCode -ne 0 -or $AeOut -notmatch "TZ_KEY=Arabian Standard Time")   { throw "Arabian Standard Time hook verification failed!" }

Write-Host "==> 3/4 Publishing ZoneShift.Windows (.NET 8 self-contained win-x64)..."
if (Test-Path $DistDir) { Remove-Item -Recurse -Force $DistDir }
dotnet publish $AppProj -c Release -r win-x64 --self-contained true -o $DistDir
if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed!" }

Copy-Item $HookDll   $DistDir -Force
Copy-Item $VerifyExe $DistDir -Force
Copy-Item $InjectExe $DistDir -Force

Write-Host "==> 4/4 Packaging $ZipPath..."
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
Compress-Archive -Path "$DistDir\*" -DestinationPath $ZipPath

Write-Host "==> Done! Windows release bundle ready at: $ZipPath"
