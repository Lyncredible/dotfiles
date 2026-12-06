# Copies an image into Herdr's folder for files-plus, named after its contents, and prints
# the name. image() only draws files there, and caches them by path. Windows PowerShell 5.1.
# -Decode: -Path holds Base64 (fetched from another machine) and is removed.
# Exit 2: no such file; 3: too large; 1: anything else. The reason goes to stderr.
param(
  [Parameter(Mandatory)][string]$Path,
  [Parameter(Mandatory)][string]$Dir,
  [Parameter(Mandatory)][string]$Ext,
  [switch]$Decode,
  [long]$Max = 50MB,
  [int]$Keep = 40
)
$ErrorActionPreference = 'Stop'
# Temporary files start with a dot: the cache trim below leaves them alone.
$temp = Join-Path $Dir ('.incoming-' + [guid]::NewGuid())
function Save-Image {
  try {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
      [Console]::Error.Write('This file is no longer available')
      return 2
    }
    $null = New-Item -ItemType Directory -Force -Path $Dir
    if ($Decode) {
      $text = [IO.File]::ReadAllText($Path)
      [IO.File]::WriteAllBytes($temp, [Convert]::FromBase64String($text))
      Remove-Item -LiteralPath $Path
      $Path = $temp
    }
    $size = (Get-Item -LiteralPath $Path).Length
    if ($size -gt $Max) {
      [Console]::Error.Write("Image too large to preview ($size bytes)")
      return 3
    }
    # .NET, not Get-FileHash: its module may not load when pwsh set PSModulePath.
    $stream = [IO.File]::OpenRead($Path)
    try { $hash = [Security.Cryptography.SHA1]::Create().ComputeHash($stream) } finally { $stream.Dispose() }
    $name = -join ($hash | ForEach-Object { $_.ToString('x2') }) + ".$Ext"
    $dest = Join-Path $Dir $name
    if (-not (Test-Path -LiteralPath $dest)) {
      if (-not $Decode) { Copy-Item -LiteralPath $Path -Destination $temp }
      # Another panel may store the same picture at the same moment.
      try { Move-Item -LiteralPath $temp -Destination $dest }
      catch { if (-not (Test-Path -LiteralPath $dest)) { throw } }
    }
    # The newest stay; the rest are only a cache. Copy-Item keeps the source's time.
    (Get-Item -LiteralPath $dest).LastWriteTime = Get-Date
    Get-ChildItem -LiteralPath $Dir -File | Where-Object { -not $_.Name.StartsWith('.') } |
      Sort-Object LastWriteTime -Descending | Select-Object -Skip $Keep |
      Remove-Item -Force -ErrorAction SilentlyContinue
    [Console]::Out.Write($name)
    return 0
  } catch {
    [Console]::Error.Write($_.Exception.Message)
    return 1
  } finally {
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    if ($Decode) { Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue }
  }
}
exit (Save-Image)
