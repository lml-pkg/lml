# bootstrap.ps1 -- Minimal one-time bootstrap to build build\lml.exe
# on Windows x64 or Windows ARM64.
# Discovers lml-pkg/lml-std via -StdDir / $env:LML_STD_DIR / ..\lml-std / ..\std,
# or clones https://github.com/lml-pkg/lml-std.git into build\std.
# Once built, `lml` builds, tests, and lints itself (`.\build\lml.exe build`).

param(
    [string]$StdDir = ""
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true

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
    # Keep the search order in sync with cli/os_win.ll. A configured root
    # must not silently fall back to a different SDK when it is incomplete.
    $sdk = $env:LML_WINSDK_DIR
    if (-not $sdk) { $sdk = $env:WindowsSdkDir }
    if (-not $sdk) {
        $sdk = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -Name KitsRoot10 -ErrorAction SilentlyContinue
    }
    if (-not $sdk) { $sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10' }
    if ($sdk -notmatch '^(?:[a-z]:[\\/]|[\\/]{2}[^\\/]+[\\/][^\\/]+)') {
        throw 'Windows SDK root must be an absolute path'
    }
    $base = Join-Path $sdk 'Lib'
    if (-not (Test-Path -LiteralPath $base)) { throw "Windows 10/11 SDK not found at $base" }
    $dirs = @(Get-ChildItem -Directory -LiteralPath $base |
        ForEach-Object {
            $v = $null
            if ($_.Name -match '^\d+(\.\d+){1,3}$' -and [version]::TryParse($_.Name, [ref]$v)) {
                [pscustomobject]@{ Dir = $_; Version = $v }
            }
        } |
        Sort-Object -Property Version -Descending |
        ForEach-Object { $_.Dir })
    foreach ($d in $dirs) {
        $um = Join-Path $d.FullName "um\$ArchSubdir"
        if (Test-Path -LiteralPath (Join-Path $um "kernel32.lib")) { return $um }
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
        (Join-Path $parent "std")
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path (Join-Path $c "core\core.ll"))) {
            return (Resolve-Path $c).Path
        }
    }
    $cloneDir = Join-Path $Root "build\std"
    $packages = (Get-Content -Raw (Join-Path $Root "lml.lock") | ConvertFrom-Json).packages
    $pin = $packages.'lml/core'.commit
    if ($pin -notmatch '^[0-9a-f]{40}([0-9a-f]{24})?$' -or
        $pin -ne $packages.'lml/json'.commit -or
        $pin -ne $packages.'lml/fs'.commit -or
        $pin -ne $packages.'lml/cli'.commit -or
        $pin -ne $packages.'lml/collections'.commit -or
        $pin -ne $packages.'lml/thread'.commit -or
        $pin -ne $packages.'lml/process'.commit) {
        throw "Missing or inconsistent lml-std commit in lml.lock"
    }
    if (-not (Test-Path (Join-Path $cloneDir ".git") -PathType Container)) {
        git clone --no-checkout https://github.com/lml-pkg/lml-std.git $cloneDir
        if ($LASTEXITCODE -ne 0) { throw "git clone lml-std failed" }
    } else {
        $dirty = git -C $cloneDir status --porcelain
        if ($LASTEXITCODE -ne 0 -or $dirty) { throw "Expected a clean build\std checkout" }
    }
    $prevNative = $PSNativeCommandUseErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        git -C $cloneDir cat-file -e "$pin^{commit}" 2>$null
        $hasCommit = ($LASTEXITCODE -eq 0)
    } finally {
        $PSNativeCommandUseErrorActionPreference = $prevNative
    }
    if (-not $hasCommit) {
        git -C $cloneDir fetch --depth 1 origin $pin
        if ($LASTEXITCODE -ne 0) { throw "Failed to fetch pinned lml-std" }
    }
    git -C $cloneDir checkout --detach $pin
    if ($LASTEXITCODE -ne 0) { throw "Failed to check out pinned lml-std" }
    $actual = git -C $cloneDir rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $actual -ne $pin) { throw "Unexpected lml-std HEAD" }
    $dirty = git -C $cloneDir status --porcelain
    if ($LASTEXITCODE -ne 0 -or $dirty) { throw "Expected a clean build\std checkout" }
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
$version = & $clang --version
if ($LASTEXITCODE -ne 0) { throw "Cannot read Clang version" }
if (($version -join " ") -notmatch 'clang version (\d+)\.' -or [int]$Matches[1] -lt 23) {
    throw "Clang 23 or newer required"
}
$lld = Find-Tool "lld-link.exe"
$readobj = Find-Tool "llvm-readobj.exe"
$sdkLib = Find-WinSdkLibDir $sdkArch
$stdRoot = Resolve-StdDir $root $StdDir
if (Test-Path (Join-Path $stdRoot ".git")) {
    $revision = git -C $stdRoot rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw "Cannot inspect lml-std revision" }
    Write-Host "  [std]  $stdRoot ($revision)"
}

$objDir = Join-Path $root "build\bootstrap-obj"
$outExe = Join-Path $root "build\lml.exe"
New-Item -ItemType Directory -Force -Path $objDir | Out-Null

# Bootstrap the standard library modules used by the driver before its own IR.
$sources = @(
    (Join-Path $stdRoot "core\core.ll"),
    (Join-Path $stdRoot "core\fmt.ll"),
    (Join-Path $stdRoot "core\arena.ll"),
    (Join-Path $stdRoot "core\hash.ll"),
    (Join-Path $stdRoot "core\rng.ll"),
    (Join-Path $stdRoot "core\slice.ll"),
    (Join-Path $stdRoot "core\strings.ll"),
    (Join-Path $stdRoot "core\core_win.ll"),
    (Join-Path $stdRoot $coreArch),
    (Join-Path $stdRoot "json\json.ll"),
    (Join-Path $stdRoot "fs\path.ll"),
    (Join-Path $stdRoot "fs\metadata.ll"),
    (Join-Path $stdRoot "fs\stream.ll"),
    (Join-Path $stdRoot "fs\atomic.ll"),
    (Join-Path $stdRoot "fs\fs_win.ll"),
    (Join-Path $stdRoot "fs\atomic_win.ll"),
    (Join-Path $stdRoot "fs\pipe_win.ll"),
    (Join-Path $stdRoot "fs\path_win.ll"),
    (Join-Path $stdRoot "cli\cli.ll"),
    (Join-Path $stdRoot "cli\argv.ll"),
    (Join-Path $stdRoot "cli\input_win.ll"),
    (Join-Path $stdRoot "collections\vec.ll"),
    (Join-Path $stdRoot "collections\collections.ll"),
    (Join-Path $stdRoot "thread\thread_win.ll"),
    (Join-Path $stdRoot "process\command.ll"),
    (Join-Path $stdRoot "process\run_win.ll"),
    (Join-Path $root "cli\os_common.ll"),
    (Join-Path $root "cli\options.ll"),
    (Join-Path $root "cli\manifest_lock.ll"),
    (Join-Path $root "cli\lint_decls.ll"),
    (Join-Path $root "cli\cli_main.ll"),
    (Join-Path $root "cli\os_win.ll")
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

# The bootstrap executable imports only Kernel32. Require a complete
# llvm-readobj report, including a DLL name in each closed import block.
try {
    $importLines = & $readobj --coff-imports $outExe
    if ($LASTEXITCODE -ne 0) { throw "llvm-readobj --coff-imports failed" }
    $sawFile = $false
    $sawCoff = $false
    $inside = $false
    $named = $false
    $imports = 0
    foreach ($rawLine in $importLines) {
        $line = $rawLine.Trim()
        if (-not $line) { continue }
        if ($line.Length -gt 511) { throw "Oversized COFF line" }
        if ($line -match '^File:\s+\S') {
            if ($sawFile -or $inside) { throw "Duplicate COFF file header" }
            $sawFile = $true
        } elseif ($line -match '^Format: COFF-(x86-64|ARM64)$') {
            if (-not $sawFile -or $sawCoff) { throw "Invalid COFF format header" }
            $sawCoff = $true
        } elseif ($line -eq 'Import {') {
            if (-not $sawCoff -or $inside) { throw "Invalid import block" }
            $inside = $true
            $named = $false
        } elseif ($line -eq '}') {
            if (-not $inside -or -not $named) { throw "Incomplete import block" }
            $inside = $false
            $imports++
        } elseif ($line -match '^Name:\s+kernel32\.dll$') {
            if (-not $inside -or $named) { throw "Unexpected DLL name" }
            $named = $true
        } elseif ($inside -and $line -match '^(ImportLookupTableRVA|ImportAddressTableRVA|Symbol):\s+.+$') {
            continue
        } elseif (-not $inside -and $imports -eq 0 -and $line -match '^(Arch|AddressSize):\s+.+$') {
            continue
        } else {
            throw "Unexpected COFF import or malformed report: $line"
        }
    }
    if ($inside -or $imports -eq 0) { throw "Missing complete kernel32.dll import" }
} catch {
    Remove-Item -Force $outExe -ErrorAction SilentlyContinue
    throw
}

$size = (Get-Item $outExe).Length
Write-Host "bootstrap: built build\lml.exe ($size bytes, zero-CRT OK)"
