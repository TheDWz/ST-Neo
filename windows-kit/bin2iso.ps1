# Convert a raw BIN (2352-byte sectors) of your own School Tycoon disc to an ISO that Windows can mount.
# Same logic as tools/bin2iso.py.
# usage: powershell -ExecutionPolicy Bypass -File bin2iso.ps1 -Bin C:\path\SchoolV1.bin
param(
    [Parameter(Mandatory = $true)][string]$Bin,
    [string]$Iso
)
$ErrorActionPreference = 'Stop'
$Bin = (Resolve-Path $Bin).Path
if (-not $Iso) { $Iso = [IO.Path]::ChangeExtension($Bin, '.iso') }
# .NET resolves relative paths against its own cwd, not PowerShell's location
$Iso = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Iso)

$reader = New-Object IO.BinaryReader([IO.File]::OpenRead($Bin))
$out = [IO.File]::Create($Iso)
try {
    $sync = [byte[]](0, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0)
    $head = $reader.ReadBytes(12)
    if ([Convert]::ToBase64String($head) -ne [Convert]::ToBase64String($sync)) {
        throw "$Bin is not a raw 2352-byte-sector image (already an ISO? mount it as-is)."
    }
    [void]$reader.BaseStream.Seek(0, 'Begin')
    while (($s = $reader.ReadBytes(2352)).Length -eq 2352) {
        # mode 1: data after a 16-byte header; mode 2 form 1: after a further 8-byte subheader
        if ($s[15] -eq 1) { $start = 16 } elseif ($s[15] -eq 2) { $start = 24 }
        else { throw "Unsupported sector mode $($s[15]) at byte $($reader.BaseStream.Position - 2352)." }
        $out.Write($s, $start, 2048)
    }
} finally {
    $out.Close(); $reader.Close()
}

$fs = [IO.File]::OpenRead($Iso)
[void]$fs.Seek(0x8028, 'Begin')
$buf = New-Object byte[] 32
[void]$fs.Read($buf, 0, 32)
$fs.Close()
$label = [Text.Encoding]::ASCII.GetString($buf).Trim()
Write-Host "Wrote $Iso (volume label '$label')"
if ($label -ne 'SchoolV1') {  # -ne is case-insensitive
    Write-Warning "The game's disc check looks for a drive labelled SCHOOLV1; this image may not pass it."
}
