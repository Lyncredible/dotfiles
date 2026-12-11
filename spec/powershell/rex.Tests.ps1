BeforeAll {
  . (Join-Path $PSScriptRoot '..\..\powershell\rex.ps1')
  $script:repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

Describe 'Sync-DotfilesRexSettings' {
  BeforeEach {
    $script:fixture = Join-Path $TestDrive ([guid]::NewGuid().ToString())
    $script:appDir = Join-Path $fixture 'Rex'
    $script:dots = Join-Path $fixture 'dots'
    $null = New-Item -ItemType Directory -Force -Path $appDir, $dots
    Copy-Item -LiteralPath (Join-Path $repo 'rex') -Destination $dots -Recurse
    $script:config = Join-Path $appDir 'config.ini'
    $script:palette = Join-Path $appDir 'palettes\dimmed_monokai.ini'
    $script:stamp = Join-Path $appDir '.dotfiles-theme.ini'
  }

  It 'skips machines without an app directory' {
    $missing = Join-Path $fixture 'missing\config.ini'
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $missing
    Test-Path (Split-Path $missing) | Should -BeFalse
  }

  It 'creates the theme and appearance defaults from <ending> sources' -ForEach @(
    @{ ending = 'LF'; newline = "`n" }
    @{ ending = 'CRLF'; newline = "`r`n" }
  ) {
    foreach ($relative in @('themes\dimmed_monokai.ini', 'settings.windows.ini')) {
      $path = Join-Path $dots "rex\$relative"
      $content = [IO.File]::ReadAllText($path).Replace("`r`n", "`n")
      [IO.File]::WriteAllText($path, $content.Replace("`n", $newline))
    }
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    Get-Content -Raw $config | Should -Match 'dark_theme_color_palette = dimmed_monokai'
    Get-Content -Raw $palette | Should -BeExactly (
      [IO.File]::ReadAllText((Join-Path $dots 'rex\themes\dimmed_monokai.ini')).Replace(
        "`r`n", "`n"))
    Get-Content -Raw $config | Should -Match 'use_system_accent_color = false'
    Get-Content -Raw $config | Should -Match 'adaptive_color_palette = false'
  }

  It 'migrates the inline palette and preserves other sections and local preferences' {
    $original = @'
font_family = My Font
theme = light
[shells.local]
theme = leave_this_alone
command = custom-shell
[palettes.dimmed_monokai]
background = #000000
[]
adaptive_color_palette = true
[palettes.local]
background = #123456
'@
    Set-Content -LiteralPath $config -Value $original -NoNewline
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    $saved = Get-Content -Raw $config
    $saved | Should -Match 'font_family = My Font'
    $saved | Should -Match 'theme = leave_this_alone'
    $saved | Should -Match 'command = custom-shell'
    $saved | Should -Match '\[palettes.local\]'
    $saved | Should -Not -Match '\[palettes.dimmed_monokai\]'
    $saved | Should -Not -Match 'adaptive_color_palette = true'
    [IO.File]::ReadAllText("$config.before-dotfiles.bak") | Should -BeExactly $original
  }

  It 'does not rewrite files or reset local choices when the repo is unchanged' {
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    $local = (Get-Content -Raw $config).Replace('theme = dark', 'theme = auto')
    [IO.File]::WriteAllText($config, $local)
    $past = [datetime]'2000-01-01'
    foreach ($file in @($config, $palette, $stamp)) { (Get-Item $file).LastWriteTime = $past }
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    [IO.File]::ReadAllText($config) | Should -BeExactly $local
    foreach ($file in @($config, $palette, $stamp)) {
      (Get-Item $file).LastWriteTime | Should -Be $past
    }
  }

  It 'applies repo updates while keeping the first backup' {
    Set-Content $config 'font_size = 13'
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    $backup = [IO.File]::ReadAllText("$config.before-dotfiles.bak")
    Add-Content (Join-Path $dots 'rex\themes\dimmed_monokai.ini') '# new version'
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    Get-Content -Raw $palette | Should -Match '# new version'
    Get-Content -Raw $config | Should -Match 'font_size = 13'
    [IO.File]::ReadAllText("$config.before-dotfiles.bak") | Should -BeExactly $backup
  }

  It 'repairs a missing palette without resetting the selected local theme' {
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    $local = (Get-Content -Raw $config).Replace('= dimmed_monokai', '= local')
    [IO.File]::WriteAllText($config, $local)
    Remove-Item -LiteralPath $palette
    Sync-DotfilesRexSettings -DotfilesDir $dots -ConfigPath $config
    Test-Path $palette | Should -BeTrue
    [IO.File]::ReadAllText($config) | Should -BeExactly $local
  }
}

Describe 'Rex Dimmed Monokai source' {
  It 'matches all Herdr terminal colors and the approved UI surface' {
    $herdr = Get-Content -Raw (Join-Path $repo 'herdr\themes\dimmed-monokai.json') |
      ConvertFrom-Json
    $ini = (Get-Content -Raw (Join-Path $repo 'rex\themes\dimmed_monokai.ini')).Replace(
      "`r`n", "`n")
    $ini | Should -Match ('(?m)^background = ' + $herdr.background + '$')
    $ini | Should -Match ('(?m)^foreground = ' + $herdr.foreground + '$')
    $ini | Should -Match ('(?m)^cursor = ' + $herdr.cursor + '$')
    $ini | Should -Match ('(?m)^terminal_selection_background = ' + $herdr.selection + '$')
    $ini | Should -Match '(?m)^surface_color = #141414$'
    for ($i = 0; $i -lt 16; $i++) {
      $ini | Should -Match ('(?m)^colors\[' + $i + '\] = ' + $herdr.ansi[$i] + '$')
    }
  }
}
