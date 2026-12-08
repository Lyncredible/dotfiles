# Rex's Windows client uses INI palettes beside its executable, not the macOS preferences.
function Sync-DotfilesRexSettings {
  param(
    [Parameter(Mandatory)][string]$DotfilesDir,
    [string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'Superlogical\Rex\config.ini')
  )
  $configDir = Split-Path -Parent $ConfigPath
  # Do not create an app installation directory on machines without Rex.
  if (-not (Test-Path -LiteralPath $configDir -PathType Container)) { return }
  $themePath = Join-Path $DotfilesDir 'rex\themes\dimmed_monokai.ini'
  $settingsPath = Join-Path $DotfilesDir 'rex\settings.windows.ini'
  if (-not (Test-Path $themePath) -or -not (Test-Path $settingsPath)) { return }
  $theme = [IO.File]::ReadAllText($themePath).Replace("`r`n", "`n")
  $settings = [IO.File]::ReadAllText($settingsPath).Replace("`r`n", "`n")
  $snapshot = $settings + "`n" + $theme
  $stamp = Join-Path $configDir '.dotfiles-theme.ini'
  $paletteDir = Join-Path $configDir 'palettes'
  $palettePath = Join-Path $paletteDir 'dimmed_monokai.ini'
  $null = New-Item -ItemType Directory -Force -Path $paletteDir
  if (-not (Test-Path $palettePath) -or [IO.File]::ReadAllText($palettePath) -cne $theme) {
    [IO.File]::WriteAllText($palettePath, $theme, [Text.UTF8Encoding]::new($false))
  }
  # Like the JSON merges, apply preferences only when the repo source changes.
  if ((Test-Path $ConfigPath) -and (Test-Path $stamp) -and
      [IO.File]::ReadAllText($stamp) -ceq $snapshot) { return }
  $managed = [ordered]@{}
  foreach ($line in $settings -split "`n") {
    if ($line -match '^([a-z_]+)\s*=\s*(.*)$') { $managed[$Matches[1]] = $Matches[2] }
  }
  $current = if (Test-Path $ConfigPath) { [IO.File]::ReadAllText($ConfigPath) } else { '' }
  # Migrate the palette installed interactively into the separate managed palette file.
  $body = [regex]::Replace($current,
    '(?ms)^\s*\[palettes\.dimmed_monokai\][^\r\n]*\r?\n.*?(?=^\s*\[|\z)', '')
  $section = ''
  $kept = foreach ($line in $body.Replace("`r`n", "`n") -split "`n") {
    if ($line -match '^\s*\[([^]]*)\]') { $section = $Matches[1] }
    if ($section -in @('', '*') -and $line -match '^\s*([a-z_]+)\s*=' -and
        $managed.Contains($Matches[1])) { continue }
    $line
  }
  $header = foreach ($entry in $managed.GetEnumerator()) { "$($entry.Key) = $($entry.Value)" }
  $updated = (($header -join "`n") + "`n`n" + ($kept -join "`n")).TrimEnd() + "`n"
  if ($updated -cne $current) {
    if ((Test-Path $ConfigPath) -and -not (Test-Path "$ConfigPath.before-dotfiles.bak")) {
      Copy-Item -LiteralPath $ConfigPath -Destination "$ConfigPath.before-dotfiles.bak"
    }
    [IO.File]::WriteAllText($ConfigPath, $updated, [Text.UTF8Encoding]::new($false))
  }
  [IO.File]::WriteAllText($stamp, $snapshot, [Text.UTF8Encoding]::new($false))
}
