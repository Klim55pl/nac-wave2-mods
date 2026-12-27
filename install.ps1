# Run ON A LAPTOP connected to the OPEN-MY-NAC Wi-Fi (ESP plugged in, engine running, parked).
#   .\install.ps1 -Mod climate-buttons -Backup    copy the files from the NAC, changes nothing
#   .\install.ps1 -Mod climate-buttons            install (run build.py first)
#   .\install.ps1 -Mod climate-buttons -Revert    back to the factory files
param(
  [Parameter(Mandatory)][ValidateSet('climate-buttons','data-screen')][string]$Mod,
  [switch]$Backup,
  [switch]$Revert,
  [string]$Ip,
  [int]$Port = 31337
)
$ErrorActionPreference = 'Stop'
if ($Backup -and $Revert) { throw 'Use -Backup or -Revert, not both.' }
$package = Join-Path $PSScriptRoot "$Mod.tgz"
if (-not $Backup -and -not (Test-Path $package)) { throw "No $Mod.tgz. First run -Backup, then: python build.py $Mod" }

function Open-Nac([string]$address, [int]$ms) {
  $c = New-Object System.Net.Sockets.TcpClient
  try {
    $w = $c.BeginConnect($address, $Port, $null, $null)
    if ($w.AsyncWaitHandle.WaitOne($ms, $false) -and $c.Connected) { $c.EndConnect($w); return $c }
  } catch {}
  $c.Close(); return $null
}
function Invoke-Nac([string]$cmd, [int]$timeoutMs = 120000) {
  $c = Open-Nac $script:Ip 5000
  if (-not $c) { throw "No connection to $($script:Ip):$Port" }
  try {
    $s = $c.GetStream(); $s.ReadTimeout = 2000
    # marker split with quotes, so that the echoed command does not look like the end
    $b = [Text.Encoding]::UTF8.GetBytes(($cmd -replace "`r", '') + "`necho __E''ND__`n")
    $s.Write($b, 0, $b.Length)
    $o = New-Object System.Text.StringBuilder; $buf = New-Object byte[] 16384
    $end = (Get-Date).AddMilliseconds($timeoutMs)
    while ((Get-Date) -lt $end) {
      try { $n = $s.Read($buf, 0, $buf.Length) } catch { continue }
      if ($n -eq 0) { break }
      [void]$o.Append([Text.Encoding]::UTF8.GetString($buf, 0, $n))
      if ($o.ToString().Contains('__END__')) { return $o.ToString().Replace('__END__', '').Trim() }
    }
    throw "The NAC did not finish responding. Last data: $($o.ToString())"
  } finally { $c.Close() }
}

if (-not $Ip) {
  foreach ($k in 2..8) { $c = Open-Nac "192.168.4.$k" 700; if ($c) { $c.Close(); $Ip = "192.168.4.$k"; break } }
  if (-not $Ip) { throw 'NAC not found at 192.168.4.2-8. Check the OPEN-MY-NAC Wi-Fi and that the engine is running.' }
}
$script:Ip = $Ip
Write-Host "NAC: $Ip"

if (-not $Revert) {
  # Copy to the laptop: the whole folder with the screens of this mod. Without it the script stops here.
  $dir = @{
    'climate-buttons' = '/media/datastore/ui/HMIApplications/Vehicle/ClimateHMILib/qml/ClimateHMILib'
    'data-screen'     = '/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StatusBar'
  }[$Mod]
  $o = Invoke-Nac "tar czf /tmp/mod-copy.tgz -C $dir . && sha256sum /tmp/mod-copy.tgz && echo __B''64__ && base64 /tmp/mod-copy.tgz; echo __E''64__; rm -f /tmp/mod-copy.tgz"
  if ($o -notmatch '(?s)([0-9a-f]{64})\s+\*?/tmp/mod-copy\.tgz.*?__B64__(.*?)__E64__') { throw "The copy failed, nothing was changed. NAC: $($o.Substring(0, [Math]::Min(300, $o.Length)))" }
  $nacSum = $Matches[1]; $data = [Convert]::FromBase64String(($Matches[2] -replace '\s', ''))
  $folder = Join-Path $PSScriptRoot 'backups'
  [void](New-Item -ItemType Directory -Force $folder)
  $file = Join-Path $folder ("$Mod-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.tgz')
  [IO.File]::WriteAllBytes($file, $data)
  if ((Get-FileHash $file -Algorithm SHA256).Hash.ToLower() -ne $nacSum) { Remove-Item $file; throw 'The copy on the laptop has a different checksum, nothing was changed.' }
  Write-Host "Copy on the laptop, checksum matches: $file"
  if ($Backup) { Write-Host "Next: python build.py $Mod"; return }
}

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($package), 'InsertLineBreaks')
$sum = (Get-FileHash $package -Algorithm SHA256).Hash.ToLower()
$remote = Invoke-Nac "rm -rf /tmp/mod /tmp/mod.tgz; base64 -d > /tmp/mod.tgz <<'XEOFX'`n$b64`nXEOFX`nsha256sum /tmp/mod.tgz"
if ($remote -notmatch $sum) { throw "The package arrived damaged, nothing was changed. NAC: $remote" }
$script = if ($Revert) { 'revert.sh' } else { 'install.sh' }
$result = Invoke-Nac "cd /tmp && tar xzf mod.tgz && sh /tmp/mod/$script; rm -rf /tmp/mod /tmp/mod.tgz"
Write-Host $result
if ($result -notmatch 'DONE:') { throw 'Stopped. Read the message above.' }
