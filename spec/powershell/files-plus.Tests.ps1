# Pester 5 tests for herdr/mods/files-plus/store-image.ps1, run as the mod runs it: in
# Windows PowerShell 5.1. Run: Invoke-Pester spec/powershell

BeforeAll {
  $script:storeScript = Join-Path $PSScriptRoot '..\..\herdr\mods\files-plus\store-image.ps1'
  function Invoke-StoreImage {
    $out = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass `
      -File $storeScript @args 2>&1
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = ($out | Out-String).Trim() }
  }
  function Get-Sha1Name([string]$Text, [string]$Ext) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $hash = [Security.Cryptography.SHA1]::Create().ComputeHash($bytes)
    (-join ($hash | ForEach-Object { $_.ToString('x2') })) + ".$Ext"
  }
}

Describe 'files-plus store-image.ps1' -Skip:(-not $IsWindows) {
  BeforeEach {
    $script:store = Join-Path $TestDrive 'images'
    $script:file = Join-Path $TestDrive 'pïc ''$(x)''.gif'
    Set-Content -LiteralPath $file -Value 'GIF89a picture' -NoNewline
    $script:name = Get-Sha1Name 'GIF89a picture' 'gif'
  }
  AfterEach { Remove-Item -Recurse -Force $store -ErrorAction SilentlyContinue }

  It 'copies the image under its content hash and prints the name' {
    $r = Invoke-StoreImage -Path $file -Dir $store -Ext gif
    $r.Code | Should -Be 0
    $r.Output | Should -BeExactly $name
    Get-Content -Raw (Join-Path $store $name) | Should -BeExactly 'GIF89a picture'
  }

  It 'keeps one copy of an unchanged image' {
    $null = Invoke-StoreImage -Path $file -Dir $store -Ext gif
    (Invoke-StoreImage -Path $file -Dir $store -Ext gif).Output | Should -BeExactly $name
    @(Get-ChildItem -Force $store).Name | Should -Be @($name)
  }

  It 'reports a missing file' {
    $r = Invoke-StoreImage -Path (Join-Path $TestDrive 'none.png') -Dir $store -Ext png
    $r.Code | Should -Be 2
    $r.Output | Should -BeExactly 'This file is no longer available'
  }

  It 'refuses an image over the size limit' {
    $r = Invoke-StoreImage -Path $file -Dir $store -Ext gif -Max 4
    $r.Code | Should -Be 3
    $r.Output | Should -Match 'too large'
    @(Get-ChildItem -Force $store) | Should -HaveCount 0
  }

  It 'decodes a Base64 image and removes the download' {
    $b64 = Join-Path $TestDrive 'in.b64'
    $text = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('GIF89a picture'))
    Set-Content -LiteralPath $b64 -Value $text -NoNewline
    (Invoke-StoreImage -Path $b64 -Dir $store -Ext gif -Decode).Output | Should -BeExactly $name
    Get-Content -Raw (Join-Path $store $name) | Should -BeExactly 'GIF89a picture'
    $b64 | Should -Not -Exist
    @(Get-ChildItem -Force $store).Name | Should -Be @($name)
  }

  It 'reports Base64 it cannot decode and leaves nothing behind' {
    $b64 = Join-Path $TestDrive 'bad.b64'
    Set-Content -LiteralPath $b64 -Value 'not base64!!' -NoNewline
    (Invoke-StoreImage -Path $b64 -Dir $store -Ext gif -Decode).Code | Should -Be 1
    $b64 | Should -Not -Exist
    @(Get-ChildItem -Force $store) | Should -HaveCount 0
  }

  It 'keeps only the newest images' {
    foreach ($n in 1, 2) {
      $f = Join-Path $TestDrive "$n.png"
      Set-Content -LiteralPath $f -Value "image $n" -NoNewline
      $stored = Join-Path $store (Invoke-StoreImage -Path $f -Dir $store -Ext png -Keep 2).Output
      (Get-Item -LiteralPath $stored).LastWriteTime = [datetime]::new(2020, 1, $n)
    }
    $f = Join-Path $TestDrive '3.png'
    Set-Content -LiteralPath $f -Value 'image 3' -NoNewline
    $null = Invoke-StoreImage -Path $f -Dir $store -Ext png -Keep 2
    Join-Path $store (Get-Sha1Name 'image 1' 'png') | Should -Not -Exist
    Join-Path $store (Get-Sha1Name 'image 2' 'png') | Should -Exist
    Join-Path $store (Get-Sha1Name 'image 3' 'png') | Should -Exist
  }
}
