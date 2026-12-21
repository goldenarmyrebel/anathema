$ErrorActionPreference = 'Continue'
$e = '@EVIDENCE_WIN@'
$out = "$e\ssd-boot63"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$log = "$out\read.log"
Set-Content -Path $log -Value 'start' -Encoding utf8
$n = 1
$disk = Get-Disk -Number $n
if ($disk.SerialNumber.Trim() -ne '@SSD_SERIAL@') {
    Add-Content -Path $log -Value ("serial mismatch: {0}" -f $disk.SerialNumber) -Encoding utf8
    exit 1
}
Set-Disk -Number $n -IsOffline $true
cmd /c "wsl --unmount >nul 2>&1"
cmd /c "wsl --mount \\.\PHYSICALDRIVE$n --bare >> ""$log"" 2>&1"
if ($LASTEXITCODE -eq 0) {
    cmd /c "wsl -d Ubuntu-22.04 -u root -- bash -lc ""tr -d '\r' < @EVIDENCE@/pull_boot63_logs.sh | bash"" >> ""$log"" 2>&1"
    cmd /c "wsl --unmount \\.\PHYSICALDRIVE$n >> ""$log"" 2>&1"
} else {
    Add-Content -Path $log -Value 'could not attach disk to WSL for log pull' -Encoding utf8
}
Add-Content -Path $log -Value 'PULL 63 DONE' -Encoding utf8
