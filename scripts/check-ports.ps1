# Проверка занятости портов, которые нужны стеку mihomo + Pi-hole.
# Запуск: powershell -ExecutionPolicy Bypass -File .\scripts\check-ports.ps1

$ErrorActionPreference = "SilentlyContinue"

$tcp = @(
    @{ Port = 53;   Name = "Pi-hole DNS (TCP)" },
    @{ Port = 1080; Name = "mihomo proxy" },
    @{ Port = 8080; Name = "Pi-hole web" },
    @{ Port = 9090; Name = "mihomo UI" }
)

$udp = @(
    @{ Port = 53; Name = "Pi-hole DNS (UDP)" }
)

function Get-OwnerName([int]$pidValue) {
    $p = Get-Process -Id $pidValue -ErrorAction SilentlyContinue
    if ($p) { return "$($p.ProcessName) (PID $pidValue)" }
    return "PID $pidValue"
}

Write-Host "Проверка портов..." -ForegroundColor Cyan

$busy = 0

foreach ($item in $tcp) {
    $listeners = Get-NetTCPConnection -LocalPort $item.Port -State Listen -ErrorAction SilentlyContinue
    if (-not $listeners) {
        Write-Host ("[OK]   TCP {0,-5} {1}" -f $item.Port, $item.Name) -ForegroundColor Green
    } else {
        $busy++
        foreach ($l in $listeners) {
            Write-Host ("[BUSY] TCP {0,-5} {1}: {2} на {3}:{4}" -f $item.Port, $item.Name, (Get-OwnerName $l.OwningProcess), $l.LocalAddress, $l.LocalPort) -ForegroundColor Yellow
        }
    }
}

foreach ($item in $udp) {
    $listeners = Get-NetUDPEndpoint -LocalPort $item.Port -ErrorAction SilentlyContinue
    if (-not $listeners) {
        Write-Host ("[OK]   UDP {0,-5} {1}" -f $item.Port, $item.Name) -ForegroundColor Green
    } else {
        $busy++
        foreach ($l in $listeners) {
            Write-Host ("[BUSY] UDP {0,-5} {1}: {2} на {3}:{4}" -f $item.Port, $item.Name, (Get-OwnerName $l.OwningProcess), $l.LocalAddress, $l.LocalPort) -ForegroundColor Yellow
        }
    }
}

Write-Host ""
$dockerService = Get-Service com.docker.service -ErrorAction SilentlyContinue
if ($dockerService) {
    $color = if ($dockerService.Status -eq "Running") { "Green" } else { "Yellow" }
    Write-Host ("Docker Desktop service: {0}" -f $dockerService.Status) -ForegroundColor $color
} else {
    Write-Host "Docker Desktop service не найден." -ForegroundColor Red
}

if ($busy -gt 0) {
    Write-Host ""
    Write-Host "Есть занятые порты. Для порта 53 чаще всего виновата служба SharedAccess (ICS):" -ForegroundColor Yellow
    Write-Host "  Get-CimInstance Win32_Service -Filter \"ProcessId=<PID>\" | Select Name,DisplayName"
    Write-Host "  Stop-Service SharedAccess"
    Write-Host "Подробности — в README, раздел «Порт 53 занят»."
    exit 1
}

Write-Host ""
Write-Host "Все нужные порты свободны." -ForegroundColor Green
