# Pester 5 tests for setup.ps1. Run: Invoke-Pester spec/powershell

BeforeAll {
  # Dot-sourcing loads the functions without running Invoke-Setup.
  . (Join-Path $PSScriptRoot '..\..\setup.ps1')
}

Describe 'Get-ProfileWrapper' {
  It 'dot-sources the repo profile between the local pre and post files' {
    $lines = (Get-ProfileWrapper -DotfilesDir 'C:\dots') -split "`r`n"
    $lines[0] | Should -BeLike "$ManagedFileHeader*"
    $lines[1] | Should -BeLike '*.pwsh_pre.ps1*'
    $lines[2] | Should -Be ". 'C:\dots\powershell\profile.ps1'"
    $lines[3] | Should -BeLike '*.pwsh_post.ps1*'
  }

  It 'escapes single quotes in the repo path' {
    Get-ProfileWrapper -DotfilesDir "C:\it's" | Should -BeLike "*. 'C:\it''s\powershell*"
  }

  It 'is valid PowerShell' {
    $errors = $null
    $null = [Management.Automation.PSParser]::Tokenize(
      (Get-ProfileWrapper -DotfilesDir "C:\it's"), [ref]$errors)
    $errors | Should -BeNullOrEmpty
  }
}

Describe 'Write-ProfileWrapper' {
  BeforeEach {
    $script:profilePath = Join-Path $TestDrive "$([guid]::NewGuid())\profile.ps1"
    $script:expected = Get-ProfileWrapper -DotfilesDir 'C:\dots'
  }

  It 'creates the profile and its folder' {
    Write-ProfileWrapper -ProfilePath $profilePath -DotfilesDir 'C:\dots'
    [IO.File]::ReadAllText($profilePath) | Should -Be $expected
  }

  It 'backs up a profile it did not write' {
    $null = New-Item -ItemType File -Force -Path $profilePath -Value 'Import-Module Foo'
    Write-ProfileWrapper -ProfilePath $profilePath -DotfilesDir 'C:\dots'
    [IO.File]::ReadAllText("$profilePath.bak") | Should -Be 'Import-Module Foo'
    [IO.File]::ReadAllText($profilePath) | Should -Be $expected
  }

  It 'replaces an older generated wrapper without a backup' {
    $old = Get-ProfileWrapper -DotfilesDir 'C:\old'
    $null = New-Item -ItemType File -Force -Path $profilePath -Value $old
    Write-ProfileWrapper -ProfilePath $profilePath -DotfilesDir 'C:\dots'
    Test-Path "$profilePath.bak" | Should -BeFalse
    [IO.File]::ReadAllText($profilePath) | Should -Be $expected
  }

  It 'leaves a current wrapper untouched' {
    Write-ProfileWrapper -ProfilePath $profilePath -DotfilesDir 'C:\dots'
    $past = [datetime]'2000-01-01'
    (Get-Item $profilePath).LastWriteTime = $past
    Write-ProfileWrapper -ProfilePath $profilePath -DotfilesDir 'C:\dots'
    (Get-Item $profilePath).LastWriteTime | Should -Be $past
    Test-Path "$profilePath.bak" | Should -BeFalse
  }
}

Describe 'Get-ProfilePath' {
  It 'is the PowerShell 7 profile, not the Windows PowerShell one' {
    Get-ProfilePath | Should -BeLike '*\PowerShell\Microsoft.PowerShell_profile.ps1'
    Get-ProfilePath | Should -Not -BeLike '*\WindowsPowerShell\*'
  }
}

Describe 'Remove-WindowsPowerShellWrapper' {
  BeforeEach {
    $script:legacy = Join-Path $TestDrive "$([guid]::NewGuid())\profile.ps1"
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $legacy)
  }

  It 'removes the wrapper an earlier setup wrote' {
    [IO.File]::WriteAllText($legacy, (Get-ProfileWrapper -DotfilesDir 'C:\dots'))
    Remove-WindowsPowerShellWrapper -ProfilePath $legacy
    Test-Path $legacy | Should -BeFalse
  }

  It 'keeps a hand-written Windows PowerShell profile' {
    [IO.File]::WriteAllText($legacy, 'Import-Module Foo')
    Remove-WindowsPowerShellWrapper -ProfilePath $legacy
    [IO.File]::ReadAllText($legacy) | Should -Be 'Import-Module Foo'
  }

  It 'does nothing when there is no profile' {
    { Remove-WindowsPowerShellWrapper -ProfilePath $legacy } | Should -Not -Throw
  }
}

Describe 'Get-GhosttyWrapper' {
  It 'includes the shared config, then the Windows config, then config.local' {
    $lines = (Get-GhosttyWrapper -DotfilesDir 'C:\my dots') -split "`r`n"
    $lines[0] | Should -BeLike "$ManagedFileHeader*"
    $lines[1] | Should -Be 'config-file = "C:\my dots\ghostty\config"'
    $lines[2] | Should -Be 'config-file = "C:\my dots\ghostty\windows"'
    $lines[3] | Should -Be 'config-file = ?config.local'
  }

  It 'points at files that exist in the repo' {
    $repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
    foreach ($name in 'config', 'windows', 'linux', 'macos', 'keys-alt') {
      Join-Path $repo "ghostty\$name" | Should -Exist
    }
  }
}

Describe 'Get-GhosttyConfigPath' {
  It 'prefers XDG_CONFIG_HOME, like Ghostty does' {
    $saved = $env:XDG_CONFIG_HOME
    try {
      $env:XDG_CONFIG_HOME = 'C:\xdg'
      Get-GhosttyConfigPath | Should -Be 'C:\xdg\ghostty\config.ghostty'
      $env:XDG_CONFIG_HOME = $null
      Get-GhosttyConfigPath | Should -Be "$env:LOCALAPPDATA\ghostty\config.ghostty"
    } finally {
      $env:XDG_CONFIG_HOME = $saved
    }
  }
}

Describe 'Write-GhosttyWrapper' {
  It 'backs up a hand-written Ghostty config and writes the wrapper' {
    $path = Join-Path $TestDrive 'ghostty\config.ghostty'
    $null = New-Item -ItemType File -Force -Path $path -Value 'font-size = 20'
    Write-GhosttyWrapper -ConfigPath $path -DotfilesDir 'C:\dots'
    [IO.File]::ReadAllText("$path.bak") | Should -Be 'font-size = 20'
    [IO.File]::ReadAllText($path) | Should -Be (Get-GhosttyWrapper -DotfilesDir 'C:\dots')
  }
}

Describe 'Get-HerdrThemesDir' {
  It 'prefers HERDR_APP_HOME, like Herdr does' {
    $saved = $env:HERDR_APP_HOME
    try {
      $env:HERDR_APP_HOME = 'C:\herdr'
      Get-HerdrThemesDir | Should -Be 'C:\herdr\themes'
      $env:HERDR_APP_HOME = $null
      Get-HerdrThemesDir | Should -Be (Join-Path $HOME '.config\herdr-app\themes')
    } finally {
      $env:HERDR_APP_HOME = $saved
    }
  }
}

Describe 'Set-HerdrThemes' {
  BeforeEach {
    $dots = Join-Path $TestDrive 'dots'
    $themes = Join-Path $TestDrive 'herdr\themes'
    Remove-Item -Recurse -Force -Path $dots, $themes -ErrorAction SilentlyContinue
    $repoTheme = New-Item -ItemType File -Force -Path "$dots\herdr\themes\mine.json" -Value '{"a":1}'
    $null = New-Item -ItemType File -Force -Path "$themes\atom-one-dark.json" -Value '{}'
    $null = New-Item -ItemType File -Force -Path "$themes\mine.json" -Value '{"old":1}'
  }

  It 'links each repo theme in place of an old copy, keeping Herdr own themes' {
    Mock New-FileLink {}
    Set-HerdrThemes -DotfilesDir $dots -ThemesDir $themes
    Should -Invoke New-FileLink -Times 1 -Exactly -ParameterFilter {
      $Path -eq "$themes\mine.json" -and $Target -eq $repoTheme.FullName
    }
    "$themes\mine.json" | Should -Not -Exist
    "$themes\atom-one-dark.json" | Should -Exist
  }

  It 'copies a theme when file links are not allowed' {
    Mock New-FileLink { throw 'A required privilege is not held by the client.' }
    Set-HerdrThemes -DotfilesDir $dots -ThemesDir $themes
    [IO.File]::ReadAllText("$themes\mine.json") | Should -Be '{"a":1}'
    (Get-Item "$themes\mine.json").LinkType | Should -BeNullOrEmpty
  }

  It 'leaves a correct link alone' {
    Remove-Item "$themes\mine.json"
    try {
      New-FileLink -Path "$themes\mine.json" -Target $repoTheme.FullName
    } catch {
      Set-ItResult -Skipped -Because 'this account cannot create file links'
      return
    }
    Mock New-FileLink {}
    Set-HerdrThemes -DotfilesDir $dots -ThemesDir $themes
    Should -Invoke New-FileLink -Times 0 -Exactly
    (Get-Item "$themes\mine.json").Target | Should -Be $repoTheme.FullName
  }

  It 'ships a Dimmed Monokai theme with 16 ANSI colors' {
    $path = Join-Path $PSScriptRoot '..\..\herdr\themes\dimmed-monokai.json'
    $theme = Get-Content -Raw $path | ConvertFrom-Json
    $theme.ansi.Count | Should -Be 16
    $theme.background | Should -Be '#1f1f1f'
  }
}

Describe 'Set-HerdrMods' {
  BeforeEach {
    $dots = Join-Path $TestDrive 'dots'
    $herdr = Join-Path $TestDrive 'herdr'
    Remove-Item -Recurse -Force -Path $dots, $herdr -ErrorAction SilentlyContinue
    $null = New-Item -ItemType File -Force -Path "$dots\herdr\mods\files-plus\main.js" -Value 'v1'
    $null = New-Item -ItemType File -Force -Path "$dots\herdr\mods\files-plus\icons\a.svg" -Value '<svg/>'
  }

  It 'copies each repo mod, not a link, and replaces a stale copy' {
    Set-HerdrMods -DotfilesDir $dots -HerdrHome $herdr
    (Get-Item "$herdr\mods\files-plus").LinkType | Should -BeNullOrEmpty
    "$herdr\mods\files-plus\icons\a.svg" | Should -Exist
    $null = New-Item -ItemType File -Force -Path "$herdr\mods\files-plus\stray.js" -Value ''
    Set-Content -NoNewline -Path "$dots\herdr\mods\files-plus\main.js" -Value 'v2'
    Set-HerdrMods -DotfilesDir $dots -HerdrHome $herdr
    Get-Content -Raw "$herdr\mods\files-plus\main.js" | Should -Be 'v2'
    "$herdr\mods\files-plus\stray.js" | Should -Not -Exist
  }

  It 'leaves an up-to-date copy alone' {
    Set-HerdrMods -DotfilesDir $dots -HerdrHome $herdr
    $before = (Get-Item "$herdr\mods\files-plus\main.js").LastWriteTimeUtc
    Start-Sleep -Milliseconds 50
    Set-HerdrMods -DotfilesDir $dots -HerdrHome $herdr
    (Get-Item "$herdr\mods\files-plus\main.js").LastWriteTimeUtc | Should -Be $before
  }
}

Describe 'Set-HerdrFilesPlusLayout' {
  BeforeEach {
    $herdr = Join-Path $TestDrive ([guid]::NewGuid())
    $main = '{"children":[{"content":{"mod":"files","props":{"bare":true}}},' +
      '{"content":{"mod":"changes"}}],"options":{"gap":{"set":{"4":{"x":1}}}}}'
    $null = New-Item -ItemType File -Force -Path "$herdr\layouts\main.json" -Value $main
  }

  It 'copies main with files-plus as the Files panel, reporting creation once' {
    Set-HerdrFilesPlusLayout -HerdrHome $herdr | Should -BeTrue
    $layout = Get-Content -Raw "$herdr\layouts\main-files-plus.json" | ConvertFrom-Json
    $layout.children[0].content.mod | Should -Be 'files-plus'
    $layout.children[0].content.props.bare | Should -BeTrue
    $layout.children[1].content.mod | Should -Be 'changes'
    $layout.title | Should -Be 'Herdr (files-plus)'
    $layout.theme.dark | Should -Be 'dimmed-monokai'
    $layout.theme.light | Should -Be 'paper'
    $layout.options.gap.set.'4'.x | Should -Be 1
    Set-HerdrFilesPlusLayout -HerdrHome $herdr | Should -BeFalse
  }

  It 'follows an updated main' {
    $null = Set-HerdrFilesPlusLayout -HerdrHome $herdr
    Set-Content -Path "$herdr\layouts\main.json" -Value '{"content":{"mod":"files"},"new":true}'
    Set-HerdrFilesPlusLayout -HerdrHome $herdr | Should -BeFalse
    $layout = Get-Content -Raw "$herdr\layouts\main-files-plus.json" | ConvertFrom-Json
    $layout.new | Should -BeTrue
    $layout.content.mod | Should -Be 'files-plus'
  }

  It 'does nothing before Herdr has written main' {
    Remove-Item "$herdr\layouts\main.json"
    Set-HerdrFilesPlusLayout -HerdrHome $herdr | Should -BeFalse
    "$herdr\layouts\main-files-plus.json" | Should -Not -Exist
  }
}

Describe 'Switch-HerdrLayout' {
  BeforeAll {
    # Pester mocks only commands that exist; CI has no Herdr.
    if (-not (Get-Command herdr-app -ErrorAction SilentlyContinue)) {
      function global:herdr-app { }
      $script:stubHerdr = $true
    }
  }
  AfterAll { if ($script:stubHerdr) { Remove-Item Function:\herdr-app } }

  BeforeEach {
    $herdr = Join-Path $TestDrive ([guid]::NewGuid())
    $null = New-Item -ItemType File -Force -Path "$herdr\shared.json" -Value '{"layout":"main","":1}'
    Mock Start-Sleep {}
  }

  It 'retries until Herdr shows the layout' {
    $script:calls = 0
    Mock herdr-app {
      $script:calls++
      if ($script:calls -eq 2) { Set-Content "$herdr\shared.json" '{"layout":"mine"}' }
      $global:LASTEXITCODE = 0
    }
    Switch-HerdrLayout -Name mine -HerdrHome $herdr | Should -BeTrue
    Should -Invoke herdr-app -Times 2 -Exactly
  }

  It 'gives up when Herdr never shows it, or is not running' {
    Mock herdr-app { $global:LASTEXITCODE = 0 }
    Switch-HerdrLayout -Name mine -HerdrHome $herdr -Tries 3 | Should -BeFalse
    Should -Invoke herdr-app -Times 3 -Exactly
    Mock herdr-app { $global:LASTEXITCODE = 1 }
    Switch-HerdrLayout -Name mine -HerdrHome $herdr | Should -BeFalse
  }
}

Describe 'Set-HerdrLayouts' {
  BeforeEach {
    Mock Set-HerdrMods {}
    Mock Switch-HerdrLayout { $true }
    Mock Write-Host {}
  }

  It 'switches to a new files-plus layout' {
    Mock Set-HerdrFilesPlusLayout { $true }
    Set-HerdrLayouts -DotfilesDir 'C:\dots'
    Should -Invoke Switch-HerdrLayout -Times 1 -Exactly -ParameterFilter {
      $Name -eq 'main-files-plus'
    }
    Should -Invoke Write-Host -Times 0 -Exactly
  }

  It 'leaves the chosen layout alone once it exists' {
    Mock Set-HerdrFilesPlusLayout { $false }
    Set-HerdrLayouts -DotfilesDir 'C:\dots'
    Should -Invoke Switch-HerdrLayout -Times 0 -Exactly
  }

  It 'tells the user to pick it when Herdr cannot switch' {
    Mock Set-HerdrFilesPlusLayout { $true }
    Mock Switch-HerdrLayout { $false }
    Set-HerdrLayouts -DotfilesDir 'C:\dots'
    Should -Invoke Write-Host -Times 1 -Exactly
  }
}

Describe 'Write-VimrcWrappers' {
  BeforeEach {
    $script:home_ = Join-Path $TestDrive ([guid]::NewGuid())
    $null = New-Item -ItemType Directory -Path $home_
  }

  It 'sources the repo .vimrc from ~/.vimrc and ~/_vimrc, with LF line endings' {
    $dots = Join-Path $TestDrive "it's here"
    Write-VimrcWrappers -DotfilesDir $dots -HomeDir $home_
    $vimrc = "$($dots.Replace('\', '/').Replace("'", "''"))/.vimrc"
    foreach ($name in '.vimrc', '_vimrc') {
      $text = [IO.File]::ReadAllText((Join-Path $home_ $name))
      $text | Should -BeLike "$VimrcHeader*"
      $text | Should -BeLike "*execute 'source' fnameescape('$vimrc')*"
      $text | Should -Not -Match "`r"
    }
  }

  It 'backs up a hand-written vimrc and leaves a current one alone' {
    Set-Content -LiteralPath (Join-Path $home_ '_vimrc') -Value 'set nu'
    Write-VimrcWrappers -DotfilesDir $TestDrive -HomeDir $home_
    Get-Content (Join-Path $home_ '_vimrc.bak') | Should -Be 'set nu'
    Write-VimrcWrappers -DotfilesDir $TestDrive -HomeDir $home_
    Test-Path (Join-Path $home_ '.vimrc.bak') | Should -BeFalse
  }
}

Describe 'Write-AutoHotkeyStartup' {
  BeforeAll {
    $script:shell = New-Object -ComObject WScript.Shell
    $script:ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey.exe'
  }
  BeforeEach {
    $script:lnk = Join-Path $TestDrive "$([guid]::NewGuid()).lnk"
  }

  It 'creates a shortcut that runs init.ahk with AutoHotkey' {
    Write-AutoHotkeyStartup -ShortcutPath $lnk -AutoHotkey $ahk -Script 'C:\my dots\init.ahk'
    $saved = $shell.CreateShortcut($lnk)
    $saved.TargetPath | Should -Be $ahk
    $saved.Arguments | Should -Be '"C:\my dots\init.ahk"'
    $saved.WorkingDirectory | Should -Be 'C:\my dots'
  }

  It 'repoints a shortcut to an old checkout' {
    $old = $shell.CreateShortcut($lnk)
    $old.TargetPath = 'C:\Code\dotfiles\init.ahk'
    $old.Save()
    Write-AutoHotkeyStartup -ShortcutPath $lnk -AutoHotkey $ahk -Script 'C:\dots\init.ahk' `
      6>$null
    $shell.CreateShortcut($lnk).TargetPath | Should -Be $ahk
  }

  It 'leaves a correct shortcut untouched' {
    Write-AutoHotkeyStartup -ShortcutPath $lnk -AutoHotkey $ahk -Script 'C:\dots\init.ahk'
    $past = [datetime]'2000-01-01'
    (Get-Item $lnk).LastWriteTime = $past
    Write-AutoHotkeyStartup -ShortcutPath $lnk -AutoHotkey $ahk -Script 'C:\dots\init.ahk'
    (Get-Item $lnk).LastWriteTime | Should -Be $past
  }
}

Describe 'Set-AutoHotkeyStartup' {
  BeforeEach {
    Mock Write-AutoHotkeyStartup {}
    Mock Start-AutoHotkey {}
  }

  It 'registers and restarts init.ahk from the repo' {
    Mock Find-AutoHotkey { 'C:\ahk.exe' }
    Set-AutoHotkeyStartup -DotfilesDir 'C:\dots'
    Should -Invoke Write-AutoHotkeyStartup -Times 1 -Exactly -ParameterFilter {
      $AutoHotkey -eq 'C:\ahk.exe' -and $Script -eq 'C:\dots\init.ahk' -and
        $ShortcutPath -like '*\Startup\init.ahk.lnk'
    }
    Should -Invoke Start-AutoHotkey -Times 1 -Exactly
  }

  It 'skips everything when AutoHotkey is missing' {
    Mock Find-AutoHotkey { $null }
    Set-AutoHotkeyStartup -DotfilesDir 'C:\dots' -WarningAction SilentlyContinue
    Should -Invoke Write-AutoHotkeyStartup -Times 0 -Exactly
    Should -Invoke Start-AutoHotkey -Times 0 -Exactly
  }
}

Describe 'Test-DotfilesPackageInstalled' {
  It 'finds a package by command or by path' {
    $byCommand = [pscustomobject]@{ Command = 'pwsh'; Paths = @() }
    $byPath = [pscustomobject]@{ Command = $null; Paths = @($PSCommandPath) }
    $missing = [pscustomobject]@{ Command = 'no-such-cmd-xyz'; Paths = @('C:\no\such.exe') }
    Test-DotfilesPackageInstalled -Package $byCommand | Should -BeTrue
    Test-DotfilesPackageInstalled -Package $byPath | Should -BeTrue
    Test-DotfilesPackageInstalled -Package $missing | Should -BeFalse
  }
}

Describe 'Set-GitInclude' {
  BeforeEach {
    # Point git's global config at a scratch file instead of ~/.gitconfig.
    $script:savedGlobal = $env:GIT_CONFIG_GLOBAL
    $env:GIT_CONFIG_GLOBAL = Join-Path $TestDrive "$([guid]::NewGuid()).gitconfig"
  }
  AfterEach {
    $env:GIT_CONFIG_GLOBAL = $savedGlobal
  }

  It 'adds the repo .gitconfig once, keeping other includes' {
    & git config --global include.path 'C:/other.gitconfig'
    Set-GitInclude -DotfilesDir 'C:\dots'
    Set-GitInclude -DotfilesDir 'C:\dots'
    $includes = @(& git config --global --get-all include.path)
    $includes | Should -Be @('C:/other.gitconfig', 'C:/dots/.gitconfig')
  }
}

Describe 'Merge-DotfilesJsonSettings' {
  BeforeEach {
    $script:dir = Join-Path $TestDrive ([guid]::NewGuid())
    $null = New-Item -ItemType Directory -Path $dir
    $script:dist = Join-Path $dir 'repo.json'
    $script:settings = Join-Path $dir 'settings.json'
    $script:applied = Join-Path $dir 'applied.json'
    function Invoke-Merge {
      Merge-DotfilesJsonSettings -Dist $dist -Settings $settings -Applied $applied
    }
    function Read-Settings { [IO.File]::ReadAllText($settings) | ConvertFrom-Json -AsHashtable }
  }

  It 'copies the repo file when there are no settings yet' {
    Set-Content -LiteralPath $dist -Value '{ "model": "opus" }'
    Invoke-Merge
    (Read-Settings).model | Should -Be 'opus'
    Test-Path $applied | Should -BeTrue
  }

  It 'lets repo keys win and keeps local-only keys in order' {
    Set-Content -LiteralPath $dist -Value '{ "permissions": { "defaultMode": "auto" } }'
    Set-Content -LiteralPath $settings -Value (
      '{ "model": "opus", "permissions": { "defaultMode": "default", "deny": ["x"] } }')
    Invoke-Merge
    $merged = Read-Settings
    @($merged.Keys) | Should -Be @('model', 'permissions')
    $merged.permissions.defaultMode | Should -Be 'auto'
    @($merged.permissions.deny) | Should -Be @('x')
  }

  It 'combines lists instead of replacing them' {
    Set-Content -LiteralPath $dist -Value '{ "permissions": { "allow": ["Bash(git:*)", "Read"] } }'
    Set-Content -LiteralPath $settings -Value '{ "permissions": { "allow": ["Read", "Edit"] } }'
    Invoke-Merge
    @((Read-Settings).permissions.allow) | Should -Be @('Read', 'Edit', 'Bash(git:*)')
  }

  It 'keeps a one-item list a list, and plain values plain' {
    Set-Content -LiteralPath $dist -Value '{ "a": ["only"], "b": 1, "c": { "d": [] } }'
    Set-Content -LiteralPath $settings -Value '{}'
    Invoke-Merge
    $text = [IO.File]::ReadAllText($settings)
    $text | Should -Match '"a": \[\s*"only"\s*\]'
    $text | Should -Match '"b": 1'
    $text | Should -Match '"d": \[\]'
  }

  It 'leaves Claude Code''s change alone until the repo file changes' {
    Set-Content -LiteralPath $dist -Value '{ "model": "opus" }'
    Invoke-Merge
    Set-Content -LiteralPath $settings -Value '{ "model": "sonnet" }'
    Invoke-Merge
    (Read-Settings).model | Should -Be 'sonnet'

    Set-Content -LiteralPath $dist -Value '{ "model": "opus", "tui": "fullscreen" }'
    Invoke-Merge
    (Read-Settings).model | Should -Be 'opus'
    (Read-Settings).tui | Should -Be 'fullscreen'
  }

  It 'leaves settings it cannot parse untouched' {
    Set-Content -LiteralPath $dist -Value '{ "model": "opus" }'
    Set-Content -LiteralPath $settings -Value '{ not json'
    Invoke-Merge 3> $null
    [IO.File]::ReadAllText($settings).Trim() | Should -Be '{ not json'
    Test-Path $applied | Should -BeFalse
  }
}

Describe 'Set-ClaudeConfig' {
  BeforeEach {
    $script:root = Join-Path $TestDrive ([guid]::NewGuid())
    $script:dots = Join-Path $root 'dot files'
    $script:claude = Join-Path $root '.claude'
    foreach ($sub in 'claude\agents', 'claude\rules', '.agents\skills\one') {
      $null = New-Item -ItemType Directory -Force -Path (Join-Path $dots $sub)
    }
    Set-Content -LiteralPath (Join-Path $dots 'claude\CLAUDE.md') -Value '- be brief'
    Set-Content -LiteralPath (Join-Path $dots 'claude\settings.json') -Value '{ "model": "opus" }'
  }

  It 'imports CLAUDE.md, links agents, rules and skills, and merges settings' {
    Set-ClaudeConfig -DotfilesDir $dots -ClaudeDir $claude
    $lines = Get-Content (Join-Path $claude 'CLAUDE.md')
    $lines[0] | Should -Be $ClaudeMdHeader
    $lines[1] | Should -Be "@$($dots.Replace('\', '/').Replace(' ', '\ '))/claude/CLAUDE.md"
    (Get-Item (Join-Path $claude 'agents')).Target | Should -Be (Join-Path $dots 'claude\agents')
    (Get-Item (Join-Path $claude 'rules')).LinkType | Should -Be 'Junction'
    (Get-Item (Join-Path $claude 'skills\one')).Target |
      Should -Be (Join-Path $dots '.agents\skills\one')
    (Get-Item (Join-Path $claude 'skills')).LinkType | Should -BeNullOrEmpty
    (Get-Content (Join-Path $claude 'settings.json') -Raw | ConvertFrom-Json).model |
      Should -Be 'opus'
  }

  It 'keeps local instructions under the import, and backs up a hand-written CLAUDE.md' {
    $null = New-Item -ItemType Directory -Force -Path $claude
    $md = Join-Path $claude 'CLAUDE.md'
    Set-Content -LiteralPath $md -Value '# mine'
    Set-ClaudeConfig -DotfilesDir $dots -ClaudeDir $claude
    Get-Content "$md.bak" | Should -Be '# mine'

    Add-Content -LiteralPath $md -Value '- local rule'
    Set-ClaudeConfig -DotfilesDir $dots -ClaudeDir $claude
    (Get-Content $md)[-1] | Should -Be '- local rule'
  }

  It 'keeps skills synced from claude.ai and a non-empty agents folder' {
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $claude 'skills\synced'),
      (Join-Path $claude 'agents')
    Set-Content -LiteralPath (Join-Path $claude 'agents\mine.md') -Value 'x'
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $claude 'rules')
    Set-Content -LiteralPath (Join-Path $claude 'rules\.gitkeep') -Value ''
    Set-ClaudeConfig -DotfilesDir $dots -ClaudeDir $claude
    Test-Path (Join-Path $claude 'skills\synced') | Should -BeTrue
    Test-Path (Join-Path $claude 'agents.bak\mine.md') | Should -BeTrue
    Test-Path (Join-Path $claude 'rules.bak') | Should -BeFalse
    (Get-Item (Join-Path $claude 'rules')).LinkType | Should -Be 'Junction'
  }

  It 'is idempotent' {
    Set-ClaudeConfig -DotfilesDir $dots -ClaudeDir $claude
    { Set-ClaudeConfig -DotfilesDir $dots -ClaudeDir $claude } | Should -Not -Throw
    Get-ChildItem $claude -Filter '*.bak' | Should -BeNullOrEmpty
  }
}

Describe 'Set-AntigravityConfig' {
  It 'merges the native Windows command and preserves local edits on a second run' {
    $repo = Resolve-Path (Join-Path $PSScriptRoot '..\..') | Select-Object -ExpandProperty Path
    $configDir = Join-Path $TestDrive 'agy config'
    $null = New-Item -ItemType Directory -Path $configDir
    $settings = Join-Path $configDir 'settings.json'
    Set-Content -LiteralPath $settings -Value '{"vimMode":true,"statusLine":{"padding":1}}'

    Set-AntigravityConfig -DotfilesDir $repo -ConfigDir $configDir
    $merged = [IO.File]::ReadAllText($settings) | ConvertFrom-Json -AsHashtable
    $merged.vimMode | Should -BeTrue
    $merged.statusLine.padding | Should -Be 1
    $merged.statusLine.command | Should -Be (
      'cd /d %USERPROFILE%\.dotfiles\antigravity && jq --binary -r -f statusline.jq')

    $merged.statusLine.enabled = $false
    $merged | ConvertTo-Json | Set-Content -LiteralPath $settings
    Set-AntigravityConfig -DotfilesDir $repo -ConfigDir $configDir
    ([IO.File]::ReadAllText($settings) | ConvertFrom-Json).statusLine.enabled | Should -BeFalse
  }
}

Describe 'Set-OpenCodeConfig' {
  It 'hides the sidebar and preserves local edits on a second run' {
    $repo = Resolve-Path (Join-Path $PSScriptRoot '..\..') | Select-Object -ExpandProperty Path
    $configDir = Join-Path $TestDrive 'opencode config'
    $null = New-Item -ItemType Directory -Path $configDir
    $settings = Join-Path $configDir 'cli.json'
    Set-Content -LiteralPath $settings `
      -Value '{"animations":true,"session":{"sidebar":"auto"},"plugins":["local-plugin"]}'

    Set-OpenCodeConfig -DotfilesDir $repo -ConfigDir $configDir
    $merged = [IO.File]::ReadAllText($settings) | ConvertFrom-Json -AsHashtable
    $merged.animations | Should -BeTrue
    $merged.session.sidebar | Should -Be 'hide'
    $merged.plugins | Should -Be @('local-plugin', 'opencode-token-metrics')
    $merged.theme.name | Should -Be 'dimmed-monokai'
    $merged.theme.mode | Should -Be 'dark'
    $theme = Join-Path $configDir 'themes\dimmed-monokai.json'
    [IO.File]::ReadAllText($theme) | Should -Be (
      [IO.File]::ReadAllText((Join-Path $repo 'opencode\themes\dimmed-monokai.json')))

    $merged.session.sidebar = 'auto'
    $merged.theme.name = 'local'
    $merged | ConvertTo-Json | Set-Content -LiteralPath $settings
    Remove-Item -LiteralPath $theme
    Set-OpenCodeConfig -DotfilesDir $repo -ConfigDir $configDir
    ([IO.File]::ReadAllText($settings) | ConvertFrom-Json).session.sidebar | Should -Be 'auto'
    ([IO.File]::ReadAllText($settings) | ConvertFrom-Json).theme.name | Should -Be 'local'
    Test-Path -LiteralPath $theme | Should -BeTrue
  }
}

Describe 'Set-AgentSkills' {
  BeforeEach {
    $script:root = Join-Path $TestDrive ([guid]::NewGuid())
    $script:dots = Join-Path $root 'dot files'
    $script:agents = Join-Path $root '.agents'
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $dots '.agents\skills\one'),
      (Join-Path $agents 'skills\other-tool')
  }

  It 'junctions each repo skill into ~/.agents/skills and keeps other skills' {
    Set-AgentSkills -DotfilesDir $dots -AgentsDir $agents
    $link = Get-Item (Join-Path $agents 'skills\one')
    $link.LinkType | Should -Be 'Junction'
    $link.Target | Should -Be (Join-Path $dots '.agents\skills\one')
    Test-Path (Join-Path $agents 'skills\other-tool') | Should -BeTrue
    { Set-AgentSkills -DotfilesDir $dots -AgentsDir $agents } | Should -Not -Throw
  }
}

Describe 'Install-NerdFont' {
  BeforeAll {
    function oh-my-posh { throw 'Unexpected call to oh-my-posh' }
  }

  BeforeEach {
    $fontDir = Join-Path $TestDrive ([guid]::NewGuid())
    $null = New-Item -ItemType Directory -Path $fontDir
    Mock oh-my-posh {}
  }

  It 'installs JetBrainsMono when only Meslo is installed' {
    Set-Content -LiteralPath (Join-Path $fontDir 'MesloLGMNerdFont-Regular.ttf') -Value 'font'
    Install-NerdFont -FontDirs @($fontDir)
    Should -Invoke oh-my-posh -Times 1 -Exactly -ParameterFilter {
      ($args -join ' ') -eq 'font install JetBrainsMono'
    }
  }

  It 'skips installation when all four Mono styles are present' {
    foreach ($style in @('Regular', 'Bold', 'Italic', 'BoldItalic')) {
      Set-Content -LiteralPath (Join-Path $fontDir "JetBrainsMonoNerdFontMono-$style.ttf") -Value 'font'
    }
    Install-NerdFont -FontDirs @($fontDir)
    Should -Invoke oh-my-posh -Times 0 -Exactly
  }
}

Describe 'Merge-CodexSettings' {
  BeforeEach {
    $script:dir = Join-Path $TestDrive ([guid]::NewGuid())
    $null = New-Item -ItemType Directory -Path $dir
    $script:dist = Join-Path $dir 'config.toml.dist'
    $script:settings = Join-Path $dir 'codex' 'config.toml'
  }

  It 'copies the dist file when there is no config yet' {
    Set-Content -LiteralPath $dist -Value 'plan_mode_reasoning_effort = "high"'
    Merge-CodexSettings -Dist $dist -Settings $settings
    Get-Content $settings | Should -Be 'plan_mode_reasoning_effort = "high"'
  }

  It 'replaces root keys, adds missing ones before the first table, and keeps tables' {
    [IO.File]::WriteAllLines($dist, [string[]]@(
      'plan_mode_reasoning_effort = "high"'
      'model_reasoning_effort = "medium"'
      ''
      '[profiles.repo]'
      'model = "repo-model"'
    ))
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $settings)
    [IO.File]::WriteAllLines($settings, [string[]]@(
      'model = "gpt-5.4"'
      'model_reasoning_effort = "low"'
      'model_reasoning_effort = "duplicate"'
      ''
      '[profiles.fast]'
      'plan_mode_reasoning_effort = "low"'
    ))
    Merge-CodexSettings -Dist $dist -Settings $settings
    Get-Content $settings | Should -Be @(
      'model = "gpt-5.4"'
      'model_reasoning_effort = "medium"'
      ''
      'plan_mode_reasoning_effort = "high"'
      '[profiles.fast]'
      'plan_mode_reasoning_effort = "low"'
    )
  }

  It 'syncs status line settings without changing other TUI settings' {
    Set-Content -LiteralPath $dist -Value @(
      '[tui]'
      'status_line = ["model", "context-used"]'
      'status_line_use_colors = true'
    )
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $settings)
    Set-Content -LiteralPath $settings -Value @(
      '[tui] # local preferences'
      'theme = "dark"'
      'status_line = [ # previously picked ]'
      '  "git-branch",'
      ']'
      '[features]'
      'hooks = true'
    )
    Merge-CodexSettings -Dist $dist -Settings $settings
    Get-Content $settings | Should -Be @(
      '[tui] # local preferences'
      'theme = "dark"'
      'status_line = ["model", "context-used"]'
      'status_line_use_colors = true'
      '[features]'
      'hooks = true'
    )
  }

  It 'adds a missing TUI table once' {
    Set-Content -LiteralPath $dist -Value @('[tui]', 'status_line = ["model"]')
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $settings)
    Set-Content -LiteralPath $settings -Value @('[features]', 'hooks = true')
    Merge-CodexSettings -Dist $dist -Settings $settings
    Merge-CodexSettings -Dist $dist -Settings $settings
    Get-Content $settings | Should -Be @(
      '[features]', 'hooks = true', '', '[tui]', 'status_line = ["model"]'
    )
  }

  It 'appends managed keys to a config with no tables, and is idempotent' {
    [IO.File]::WriteAllLines($dist, [string[]]@('a = 1', 'b = 2'))
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $settings)
    [IO.File]::WriteAllLines($settings, [string[]]@('b = 0', 'c = 3'))
    Merge-CodexSettings -Dist $dist -Settings $settings
    Merge-CodexSettings -Dist $dist -Settings $settings
    Get-Content $settings | Should -Be @('b = 2', 'c = 3', 'a = 1')
  }

  It 'does nothing without the dist file' {
    Merge-CodexSettings -Dist (Join-Path $dir 'missing') -Settings $settings
    Test-Path $settings | Should -BeFalse
  }
}

Describe 'repo .gitconfig' {
  It 'loads in Git for Windows, which setup.sh includes it into' {
    $gitconfig = (Resolve-Path (Join-Path $PSScriptRoot '..\..\.gitconfig')).Path
    $repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    # Integer settings are only checked when git reads them, so run a real command.
    $out = & git -c "include.path=$gitconfig" -C $repo status --short 2>&1
    $LASTEXITCODE | Should -Be 0 -Because "$out"
  }

  It 'does not pin http.sslBackend, which gnutls-only git builds reject' {
    $gitconfig = (Resolve-Path (Join-Path $PSScriptRoot '..\..\.gitconfig')).Path
    $backend = & git config --file $gitconfig http.sslBackend
    $backend | Should -BeNullOrEmpty
  }
}

Describe 'install.ps1 bootstrap' {
  # A fresh Windows machine only has Windows PowerShell 5.1, so install.ps1 must run there.
  BeforeAll {
    $script:install = (Resolve-Path (Join-Path $PSScriptRoot '..\..\install.ps1')).Path
  }

  It 'is ASCII, since 5.1 reads BOM-less scripts as ANSI' {
    $bytes = [IO.File]::ReadAllBytes($install)
    @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
  }

  It 'parses in Windows PowerShell 5.1' -Skip:(-not (Get-Command powershell.exe -EA 0)) {
    $command = '$t = $null; $e = $null; ' +
      "[void][Management.Automation.Language.Parser]::ParseFile('$install', [ref]`$t, [ref]`$e); " +
      '$e | ForEach-Object { $_.Message }; "errors=$($e.Count)"'
    $out = & powershell.exe -NoProfile -NonInteractive -Command $command
    $out | Should -Contain 'errors=0' -Because ($out -join "`n")
  }

  It 'installs pwsh and runs setup.ps1 with it' {
    $text = [IO.File]::ReadAllText($install)
    $text | Should -Match "Install-WingetPackage -Id 'Microsoft.PowerShell' -Command 'pwsh'"
    $text | Should -Match '& pwsh -NoProfile -ExecutionPolicy Bypass -File'
  }
}

Describe 'repo PowerShell files' {
  It 'parse without errors' {
    $root = Join-Path $PSScriptRoot '..\..'
    $files = @(Get-ChildItem (Join-Path $root 'powershell') -Filter '*.ps1') +
      @(Get-Item (Join-Path $root 'setup.ps1'), (Join-Path $root 'install.ps1'))
    foreach ($file in $files) {
      $errors = $null
      $null = [Management.Automation.PSParser]::Tokenize(
        [IO.File]::ReadAllText($file.FullName), [ref]$errors)
      $errors | Should -BeNullOrEmpty -Because $file.Name
    }
  }

  It 'include a theme that oh-my-posh accepts' -Skip:(-not (Get-Command oh-my-posh -EA 0)) {
    $theme = Join-Path $PSScriptRoot '..\..\powershell\p10k.omp.json'
    # Inside an oh-my-posh shell, the session's POSH_* variables override --config.
    $saved = Get-ChildItem env: | Where-Object Name -like 'POSH_*'
    $saved | ForEach-Object { Remove-Item "env:$($_.Name)" }
    try {
      $out = & oh-my-posh print primary --config $theme --shell pwsh --plain 2>&1
    } finally {
      $saved | ForEach-Object { Set-Item "env:$($_.Name)" $_.Value }
    }
    $LASTEXITCODE | Should -Be 0
    "$out" | Should -Match '\u276f'
  }
}
