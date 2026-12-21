$ErrorActionPreference = 'Continue'
$e = '@EVIDENCE_WIN@'
$log = "$e\ssd-update60-wsl.log"
Set-Content -Path $log -Value 'start' -Encoding utf8
$n = 1
$disk = Get-Disk -Number $n
if ($disk.SerialNumber.Trim() -ne '@SSD_SERIAL@') {
    Add-Content -Path $log -Value ("serial mismatch: {0}, nothing written" -f $disk.SerialNumber) -Encoding utf8
    exit 1
}
Add-Content -Path $log -Value ("{0:T} SSD is disk {1} (@SSD_SERIAL@); attaching to WSL" -f (Get-Date), $n) -Encoding utf8
Set-Disk -Number $n -IsOffline $true
cmd /c "wsl --unmount >nul 2>&1"
cmd /c "wsl --mount \\.\PHYSICALDRIVE$n --bare >> ""$log"" 2>&1"
if ($LASTEXITCODE -ne 0) {
    Add-Content -Path $log -Value 'wsl --mount FAILED' -Encoding utf8
    exit 1
}
cmd /c "wsl -d Ubuntu-22.04 -u root -- bash -lc ""tr -d '\r' < @EVIDENCE@/update60_wsl.sh | bash"" >> ""$log"" 2>&1"
$rc = $LASTEXITCODE
cmd /c "wsl --unmount \\.\PHYSICALDRIVE$n >> ""$log"" 2>&1"
Add-Content -Path $log -Value ("{0:T} UPDATE60 WSL DONE rc={1}" -f (Get-Date), $rc) -Encoding utf8
exit $rc
