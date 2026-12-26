param([switch]$NoRestore)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$compiler = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    "$HOME\AppData\Local\Programs\Inno Setup 6\ISCC.exe"
    "$([Environment]::GetFolderPath('ProgramFilesX86'))\Inno Setup 6\ISCC.exe"
    (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (!$compiler) { throw 'Install Inno Setup 6.7 first.' }

# Use a fresh staging folder so old build artifacts cannot enter the installer.
$stage = Join-Path "$root\bin" ("payload-" + [guid]::NewGuid())
$extra = @()
if ($NoRestore) { $extra += '--no-restore' }
dotnet publish "$root\TokenEyes.csproj" -c Release -r win-x64 --self-contained true -o $stage -p:DebugType=None -p:SatelliteResourceLanguages=zh-Hans @extra
if ($LASTEXITCODE) { throw 'Publish failed' }

$runtime = (Get-Content "$stage\TokenEyes.runtimeconfig.json" -Raw | ConvertFrom-Json).runtimeOptions.includedFrameworks
$packages = (Get-Content "$root\obj\project.assets.json" -Raw | ConvertFrom-Json).packageFolders.PSObject.Properties.Name
foreach ($framework in $runtime) {
    $id = $framework.name.ToLowerInvariant() + '.runtime.win-x64'
    $package = $packages | ForEach-Object { Join-Path $_ "$id\$($framework.version)" } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (!$package) { throw "Missing runtime package $id" }
    $license = Get-ChildItem $package -File | Where-Object Name -Match '^LICENSE(\.txt)?$'
    if (!$license) { throw "Missing license for $id" }
    Copy-Item $license.FullName "$stage\$id-LICENSE.txt"
    if (Test-Path "$package\THIRD-PARTY-NOTICES.TXT") {
        Copy-Item "$package\THIRD-PARTY-NOTICES.TXT" "$stage\$id-NOTICES.txt"
    }
}
foreach ($file in 'TokenEyes.exe','tokeneyes_core.dll','hostfxr.dll','coreclr.dll','PresentationFramework.dll') {
    if (!(Test-Path "$stage\$file")) { throw "Missing $file" }
}
Set-Content "$stage\TokenEyes.install" 'TokenEyes Windows x64' -Encoding ascii
& $compiler /Qp "/DPayload=$stage" "$PSScriptRoot\TokenEyes.iss"
if ($LASTEXITCODE) { throw 'Installer compilation failed' }
