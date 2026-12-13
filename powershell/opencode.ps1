# OpenCode reads ~/.config/opencode on Windows too. Windows gets a copy of the theme
# where zsh links it; cli.json merges with the Claude Code policy. Setup runs can
# overlap, so let the first sync finish, like Codex.
function Sync-DotfilesOpenCodeSettings {
  param(
    [Parameter(Mandatory)][string]$DotfilesDir,
    [string]$ConfigDir = (Join-Path $HOME '.config\opencode')
  )
  $dist = Join-Path $DotfilesDir 'opencode\cli.json'
  if (-not (Test-Path -LiteralPath $dist)) { return }
  $null = New-Item -ItemType Directory -Force -Path $ConfigDir
  $lock = Open-DotfilesUpdateLock -Path (Join-Path $ConfigDir 'cli.json.dotfiles.lock')
  if ($null -eq $lock) { return }
  try {
    $theme = Join-Path $DotfilesDir 'opencode\themes\dimmed-monokai.json'
    if (Test-Path -LiteralPath $theme) {
      $themesDir = Join-Path $ConfigDir 'themes'
      $null = New-Item -ItemType Directory -Force -Path $themesDir
      $target = Join-Path $themesDir 'dimmed-monokai.json'
      if (-not (Test-Path -LiteralPath $target) -or
          [IO.File]::ReadAllText($target) -cne [IO.File]::ReadAllText($theme)) {
        Copy-Item -LiteralPath $theme -Destination $target -Force
      }
    }
    Merge-DotfilesJsonSettings -Dist $dist -Settings (Join-Path $ConfigDir 'cli.json') `
      -Applied (Join-Path $ConfigDir '.dotfiles-cli.json')
  } finally {
    $lock.Dispose()
  }
}
