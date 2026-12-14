# bootstrap.ps1 -- Minimal one-time bootstrap to build build\lml.exe
# on Windows x64 or Windows ARM64.
# Discovers lml-pkg/lml-std via -StdDir / $env:LML_STD_DIR / ..\lml-std / ..\std,
# or clones https://github.com/lml-pkg/lml-std.git into build\std.
# Once built, `lml` builds, tests, and lints itself (`.\build\lml.exe build`).

param(
    [string]$StdDir = ""
)

$ErrorActionPreference = "Stop"

function Find-Tool([string]$Name) {
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        (Join-Path $env:USERPROFILE "scoop\apps\llvm\current\bin\$Name"),
        "C:\Program Files\LLVM\bin\$Name",
        "C:\Program Files (x86)\LLVM\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\Llvm\x64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Tools\Llvm\x64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Tools\Llvm\x64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Tools\Llvm\x64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\Llvm\ARM64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Tools\Llvm\ARM64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Tools\Llvm\ARM64\bin\$Name",
        "C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Tools\Llvm\ARM64\bin\$Name"
    )
    foreach ($p in $candidates) {
        if (Test-Path $p) { return $p }
    }
    throw "Required tool not found: $Name"
}

function Find-WinSdkLibDir([string]$ArchSubdir) {
    $base = "C:\Program Files (x86)\Windows Kits\10\Lib"
    if (-not (Test-Path $base)) { throw "Windows 10/11 SDK not found at $base" }
    $dirs = Get-ChildItem -Directory $base | Sort-Object Name -Descending
    foreach ($d in $dirs) {
        $um = Join-Path $d.FullName "um\$ArchSubdir"
        if (Test-Path (Join-Path $um "kernel32.lib")) { return $um }
    }
    throw "Windows SDK um\$ArchSubdir\kernel32.lib not found under $base"
}

function Resolve-StdDir([string]$Root, [string]$Explicit) {
    $candidates = @()
    if ($Explicit) { $candidates += $Explicit }
    if ($env:LML_STD_DIR) { $candidates += $env:LML_STD_DIR }
    $parent = Split-Path -Parent $Root
    $candidates += @(
        (Join-Path $parent "lml-std"),
        (Join-Path $parent "std"),
        (Join-Path $Root "build\std")
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path (Join-Path $c "core\core.ll"))) {
            return (Resolve-Path $c).Path
        }
    }
    $cloneDir = Join-Path $Root "build\std"
    Write-Host "  [git]  cloning lml-pkg/lml-std -> build\std"
    git clone --depth 1 https://github.com/lml-pkg/lml-std.git $cloneDir
    if ($LASTEXITCODE -ne 0) { throw "git clone lml-pkg/lml-std failed (pass -StdDir or set LML_STD_DIR)" }
    return (Resolve-Path $cloneDir).Path
}

$isArm64 = ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") -or ($env:PROCESSOR_ARCHITEW6432 -eq "ARM64")
if ($isArm64) {
    $triple   = "aarch64-pc-windows-msvc"
    $machine  = "ARM64"
    $sdkArch  = "arm64"
    $coreArch = "core\core_win_arm64.ll"
} else {
    $triple   = "x86_64-pc-windows-msvc"
    $machine  = "X64"
    $sdkArch  = "x64"
    $coreArch = "core\core_win_x64.ll"
}

$root = $PSScriptRoot
$clang = Find-Tool "clang.exe"
$lld = Find-Tool "lld-link.exe"
$readobj = Find-Tool "llvm-readobj.exe"
$sdkLib = Find-WinSdkLibDir $sdkArch
$stdRoot = Resolve-StdDir $root $StdDir

$objDir = Join-Path $root "build\bootstrap-obj"
$outExe = Join-Path $root "build\lml.exe"
New-Item -ItemType Directory -Force -Path $objDir | Out-Null

$sources = @((Join-Path $stdRoot "core\core.ll"))
foreach ($optMod in @("core\fmt.ll", "core\arena.ll", "core\hash.ll", "core\rng.ll")) {
    $optPath = Join-Path $stdRoot $optMod
    if (Test-Path $optPath) { $sources += $optPath }
}
$sources += @(
    (Join-Path $stdRoot "core\core_win.ll"),
    (Join-Path $stdRoot $coreArch),
    (Join-Path $stdRoot "json\json.ll"),
    (Join-Path $root "cli\os_common.ll"),
    (Join-Path $root "cli\os_win.ll"),
    (Join-Path $root "cli\manifest_lock.ll"),
    (Join-Path $root "cli\lint_decls.ll"),
    (Join-Path $root "cli\cli_main.ll")
)

$bcs = @()
for ($i = 0; $i -lt $sources.Count; $i++) {
    $src = $sources[$i]
    $bc = Join-Path $objDir ("{0}_{1}.bc" -f $i, [IO.Path]::GetFileNameWithoutExtension($src))
    Write-Host "  [cc]   $src"
    & $clang -target $triple -Oz -flto -fno-stack-protector -Wno-override-module -c $src -o $bc
    if ($LASTEXITCODE -ne 0) { throw "clang failed on $src" }
    $bcs += $bc
}

Write-Host "  [link] build\lml.exe ($triple)"
$linkArgs = @(
    "/NOLOGO",
    "/OUT:$outExe",
    "/MACHINE:$machine",
    "/SUBSYSTEM:CONSOLE",
    "/ENTRY:mainCRTStartup",
    "/NODEFAULTLIB",
    "/OPT:REF",
    "/OPT:ICF",
    "/OPT:LLDTAILMERGE",
    "/MERGE:.rdata=.text",
    "/LIBPATH:$sdkLib"
) + $bcs + @("kernel32.lib")

& $lld @linkArgs
if ($LASTEXITCODE -ne 0) { throw "lld-link failed" }

# Fail-closed Zero-CRT verification: verify File: header and scan ONLY Name: entries
$importLines = & $readobj --coff-imports $outExe
if ($LASTEXITCODE -ne 0) {
    Remove-Item -Force $outExe -ErrorAction SilentlyContinue
    throw "ERROR: llvm-readobj --coff-imports failed with exit code $LASTEXITCODE"
}
$sawFile = $false
foreach ($rawLine in $importLines) {
    $line = $rawLine.Trim()
    if ($line -match '(?i)^File:') {
        $sawFile = $true
        continue
    }
    if ($line -match '(?i)^Name:\s*(.+)$') {
        $dllName = $Matches[1].Trim()
        if ($dllName -match '(?i)(ucrt|vcruntime|msvcrt|msvcr|msvcp|concrt|api-ms-win-crt)') {
            Remove-Item -Force $outExe -ErrorAction SilentlyContinue
            throw "ERROR: build\lml.exe imports forbidden CRT DLL: $dllName"
        }
    }
}
if (-not $sawFile) {
    Remove-Item -Force $outExe -ErrorAction SilentlyContinue
    throw "ERROR: llvm-readobj produced unexpected output (missing File: header)"
}

$size = (Get-Item $outExe).Length
Write-Host "bootstrap: built build\lml.exe ($size bytes, zero-CRT OK)"
