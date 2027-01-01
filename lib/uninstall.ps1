# Copyright 2026 vfox-erlang contributors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

param([Parameter(Mandatory)][string]$Sdk)
$ErrorActionPreference = 'Stop'
# NSIS records the absolute path vfox supplied, including 8.3 components.
# GetFullPath would expand those names and miss the registry entries.
$root = [IO.Path]::Combine($Sdk, 'release')
$exe = [IO.Path]::Combine($root, 'Uninstall.exe')
foreach ($path in @([IO.Path]::GetDirectoryName($Sdk), $Sdk, $root, $exe)) {
    try { $attributes = [IO.File]::GetAttributes($path) }
    catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { return }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to clean up through a reparse point: $path"
    }
}
# A read lock or access denial must stop removal before any registration changes.
[IO.File]::OpenRead($exe).Dispose()

# NSIS removes the app key from BOTH hives. The Ericsson key uses the
# emulator version, not the OTP release or the name vfox assigned to a copy.
$base = 'Software\Ericsson\Erlang'
$uninstall = 'Software\Microsoft\Windows\CurrentVersion\Uninstall'
$commands = @($exe, ('"' + $exe + '"'))
$hives = foreach ($name in 'LocalMachine', 'CurrentUser') {
    [Microsoft.Win32.RegistryKey]::OpenBaseKey($name, 'Registry32')
}
$erts = @(Get-ChildItem -LiteralPath $root -Directory -Filter 'erts-*')
$installs = if ($erts.Count) {
    if ($erts.Count -ne 1 -or $erts[0].Name -notmatch '^erts-(\d+(?:\.\d+)*)$') {
        throw "Cannot identify the ERTS version under $root"
    }
    "$base\$($Matches[1])"
} else {
    # NSIS can finish before vfox can rename the version directory. On retry
    # only look for leftover numeric ERTS keys pointing at this exact release.
    foreach ($hive in $hives) {
        $key = $hive.OpenSubKey($base)
        if (!$key) { continue }
        try {
            foreach ($version in $key.GetSubKeyNames()) {
                if ($version -match '^\d+(?:\.\d+)*$') { "$base\$version" }
            }
        } finally { $key.Close() }
    }
}

function Get-Registration($hive, $path, $name) {
    $key = $hive.OpenSubKey($path)
    if ($key) {
        try {
            $value = $key.GetValue($name, '', 'DoNotExpandEnvironmentNames')
            if ($value -is [string]) { return $value }
            return ''
        }
        finally { $key.Close() }
    }
}

# OTP 25 switched from e.g. "Erlang OTP 24 (12.3.2.6)" to "Erlang OTP".
# On retry erts-* may be gone. In either case only an exact UninstallString
# identifies an entry as ours, never the display name or the vfox alias.
function Get-AppKeys($hive) {
    $key = $hive.OpenSubKey($uninstall)
    if (!$key) { return }
    try {
        foreach ($name in $key.GetSubKeyNames()) {
            if ($name -eq 'Erlang OTP' -or
                ($name -match '^Erlang OTP [0-9]+ \(([0-9]+(?:\.[0-9]+)*)\)\z' -and
                 (!$erts.Count -or $erts[0].Name -eq "erts-$($Matches[1])"))) {
                "$uninstall\$name"
            }
        }
    } finally { $key.Close() }
}

$ownsApp = $false
$shared = $false
$folders = @()
foreach ($hive in $hives) {
    foreach ($app in (Get-AppKeys $hive)) {
        $command = Get-Registration $hive $app 'UninstallString'
        if ($command -in $commands) { $ownsApp = $true }
        elseif ($null -ne $command) { $shared = $true }
    }

    foreach ($install in $installs) {
        $owner = Get-Registration $hive $install ''
        if ($owner -eq $root) {
            $folders += Get-Registration $hive $install 'Start Menu Folder'
        } elseif ($null -ne $owner) { $shared = $true }
    }
}

# Different patches of one OTP release can share a Start menu folder. NSIS
# deletes by name alone. Check every target, including the older werl launcher.
$targets = @{
    'Erlang.lnk' = @("$root\bin\erl.exe", "$root\bin\werl.exe")
    'Erlang Documentation.lnk' = @("$root\doc\index.html")
    'Uninstall.lnk' = @($exe)
}
$links = @{}
foreach ($folder in $folders) {
    if (!$folder) { continue }
    if ($folder -notmatch '^Erlang OTP [0-9.]+ \((x64|i386|arm64)\)$') {
        $shared = $true
        continue
    }
    foreach ($scope in 'CommonPrograms', 'Programs') {
        $programs = [Environment]::GetFolderPath($scope)
        if (!$programs) { continue }
        $dir = [IO.Path]::Combine($programs, $folder)
        if (![IO.Directory]::Exists($dir)) { continue }
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) {
            $shared = $true
            continue
        }
        # Shell.Application preserves Unicode paths outside the ANSI code page.
        $shell = New-Object -ComObject Shell.Application
        $menu = $shell.NameSpace($dir)
        foreach ($name in $targets.Keys) {
            $path = [IO.Path]::Combine($dir, $name)
            if (![IO.File]::Exists($path)) { continue }
            # The shell may return the long spelling of a shortcut target.
            $expected = foreach ($target in $targets[$name]) {
                $target
                [IO.Path]::GetFullPath($target)
            }
            if (!$menu -or ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -or
                $menu.ParseName($name).GetLink.Path -notin $expected) {
                $shared = $true
            } else { $links[$path] = $dir }
        }
    }
}

# NSIS recursively deletes both HKCR trees after checking only the extension
# and icon. Allow that only if neither underlying hive has any extra entries.
function Test-InstallerDefaults($hive, $defaults) {
    foreach ($path in $defaults.Keys) {
        $key = $hive.OpenSubKey($path)
        if (!$key) { continue }
        try {
            foreach ($name in $key.GetValueNames()) {
                if ($name -or $key.GetValueKind('') -ne 'String' -or
                    $key.GetValue('') -notin $defaults[$path]) { return $false }
            }
            foreach ($child in $key.GetSubKeyNames()) {
                if (!$defaults.Contains("$path\$child")) { return $false }
            }
        } finally { $key.Close() }
    }
    return $true
}

$types = @{
    erl = @('ErlangSource', 'Erlang source file')
    hrl = @('ErlangHeader', 'Erlang header file')
    beam = @('ErlangBeam', 'Erlang beam code')
}
# OTP optionally registers Windows Write. Never trust a write.exe found on PATH.
$write = foreach ($dir in 'System', 'SystemX86') {
    '"' + [Environment]::GetFolderPath($dir) + '\write.exe" "%1"'
}
$cleanup = [ordered]@{}
foreach ($ext in $types.Keys) {
    $type, $title = $types[$ext]
    $association = "Software\Classes\.$ext"
    $class = "Software\Classes\$type"
    $icon = "$root\usr\lib\icons\${ext}_icon.ico"
    # Children precede their parents so empty keys can be pruned bottom up.
    $defaults = [ordered]@{ "$class\DefaultIcon" = $icon }
    if ($ext -eq 'erl') { $defaults["$class\shell\compile\command"] = '"' + $root + '\bin\erlc.exe" "%1"' }
    $direct = @($defaults.Keys)
    if ($ext -eq 'erl') { $defaults["$class\shell\compile"] = 'Compile' }
    if ($ext -ne 'beam') {
        $defaults["$class\shell\open\command"] = $write
        $defaults["$class\shell\open"] = ''
        $defaults["$class\shell"] = @('', 'Open')
    }
    $defaults[$class] = $title
    $defaults[$association] = $type

    $paths = $defaults.Keys
    foreach ($hive in $hives) {
        $binding = Get-Registration $hive $association ''
        if ($null -eq $binding -and $null -eq (Get-Registration $hive $class '')) { continue }
        if ($binding -ne $type -or (Get-Registration $hive "$class\DefaultIcon" '') -ne $icon -or
            !(Test-InstallerDefaults $hive $defaults)) {
            # Preserve shared bindings and verbs. Only the exact icon and
            # compiler paths identify this installation independently.
            $shared = $true
            $paths = $direct
            break
        }
    }
    foreach ($path in $paths) { $cleanup[$path] = $defaults[$path] }
}

if ($erts.Count -and $ownsApp -and !$shared -and $folders.Count) {
    # _?= runs it in place, so we wait for cleanup, not just its launcher.
    $process = Start-Process -FilePath $exe -ArgumentList "/S _?=$root" -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Erlang/OTP uninstaller failed: $($process.ExitCode)" }
}

# For a shared install, clean only the exact records and links owned by this
# release. Older uninstallers can leave a nonempty ERTS key behind too.
foreach ($path in $links.Keys) {
    if (![IO.File]::Exists($path)) { continue }
    $dir = $links[$path]
    [IO.File]::Delete($path)
    if (![IO.Directory]::GetFileSystemEntries($dir).Length) { [IO.Directory]::Delete($dir) }
}
foreach ($hive in $hives) {
    foreach ($path in $cleanup.Keys) {
        $value = Get-Registration $hive $path ''
        if ($null -eq $value -or $value -notin $cleanup[$path]) { continue }
        $key = $hive.OpenSubKey($path, $true)
        try {
            if ($value -and $key.GetValueKind('') -eq 'String' -and $key.GetValue('') -eq $value) {
                $key.DeleteValue('')
            }
            $empty = !$key.ValueCount -and !$key.SubKeyCount
        } finally { $key.Close() }
        if ($empty) { $hive.DeleteSubKey($path) }
    }
    foreach ($app in (Get-AppKeys $hive)) {
        if ((Get-Registration $hive $app 'UninstallString') -in $commands) { $hive.DeleteSubKey($app) }
    }
    foreach ($install in $installs) {
        if ((Get-Registration $hive $install '') -eq $root) { $hive.DeleteSubKey($install) }
    }
}
