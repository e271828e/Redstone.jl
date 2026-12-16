# Prints the fault and the stacks of each crash dump. The dumps stay on the runner.
$cdb = "C:\Program Files (x86)\Windows Kits\10\Debuggers\x64\cdb.exe"
Write-Output "cdb present: $(Test-Path $cdb)"
Get-WinEvent -FilterHashtable @{LogName='Application'; ProviderName='Application Error','julia'} -ErrorAction SilentlyContinue |
  Select-Object -First 12 | ForEach-Object { Write-Output "EVENT $($_.TimeCreated) $($_.ProviderName)"; Write-Output $_.Message }
New-Item -ItemType Directory -Force .crash/logs | Out-Null
$dumps = Get-ChildItem D:\dumps -Filter *.dmp -ErrorAction SilentlyContinue
Write-Output "dumps: $($dumps.Count)"
foreach ($d in $dumps) {
  Write-Output "######## $($d.Name) $([math]::Round($d.Length/1MB)) MB"
  if (-not (Test-Path $cdb)) { continue }
  $out = & $cdb -z $d.FullName -c ".lines -d; .exr -1; .ecxr; r; u @rip-18 L12; k 80; !teb; lm; ~*k 40; q" 2>&1 | Out-String
  $m = [regex]::Match($out, 'Attempt to \w+ (?:from|to) address ([0-9a-f`]+)')
  if ($m.Success) { $out += (& $cdb -z $d.FullName -c "!address $($m.Groups[1].Value); q" 2>&1 | Out-String) }
  # The frames under the stack walker's recursion: what it was walking, and why.
  $full = & $cdb -z $d.FullName -c ".lines -d; .ecxr; kn 0n20000; q" 2>&1 | Where-Object { $_ -match '^[0-9a-f]{2,} ' }
  $origin = $full | Select-Object -Last 45 | Out-String
  Write-Output "ORIGIN of $($d.Name), the oldest 45 of $($full.Count) frames"; Write-Output $origin
  $out += $origin
  $out | Out-File -Encoding utf8 ".crash/logs/$($d.BaseName).cdb.txt"
  ($out -split "`n") | Select-Object -First 60 | Write-Output
}
