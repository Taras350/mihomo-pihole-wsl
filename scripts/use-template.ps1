<#
.SYNOPSIS
    Переключает шаблон правил mihomo (CONFIG в .env) и перезапускает контейнер.

.EXAMPLE
    .\scripts\use-template.ps1
    Показывает меню доступных шаблонов.

.EXAMPLE
    .\scripts\use-template.ps1 stargate-lite.yaml
    Включает шаблон stargate-lite.yaml без меню.

.EXAMPLE
    .\scripts\use-template.ps1 stargate-nano.yaml -NoRestart
    Меняет только .env, контейнер перезапустите сами.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Name,

    [switch]$NoRestart
)

$ErrorActionPreference = 'Stop'

$root    = Split-Path -Parent $PSScriptRoot
$tplRoot = Join-Path $root 'templates'
$envFile = Join-Path $root '.env'

$descriptions = @{
    'default_config.yaml' = 'штатный шаблон upstream'
    'stargate-nano.yaml'  = 'минимум правил, ~19 КБ'
    'stargate-mini.yaml'  = 'средний набор, ~33 КБ'
    'stargate-lite.yaml'  = 'базовый сбалансированный, ~41 КБ'
    'stargate.yaml'       = 'полный набор, ~52 КБ'
    'stargate-area.yaml'  = 'группы по странам (+ user_sh)'
    'stargate-chain.yaml' = 'цепочки через РФ (+ user_sh)'
}

# Доступные шаблоны: default + templates/*.yaml + templates/*/*.yaml
$templates = New-Object System.Collections.Generic.List[string]
[void]$templates.Add('default_config.yaml')

Get-ChildItem -Path $tplRoot -Filter '*.yaml' -File -ErrorAction SilentlyContinue |
    Sort-Object Name | ForEach-Object { [void]$templates.Add($_.Name) }

Get-ChildItem -Path $tplRoot -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -eq 'area' -or $_.Name -eq 'chain' } |
    ForEach-Object {
        Get-ChildItem -Path $_.FullName -Filter '*.yaml' -File |
            Sort-Object Name | ForEach-Object { [void]$templates.Add($_.Name) }
    }

if (-not (Test-Path $envFile)) {
    throw 'Не найден .env. Скопируйте .env.example в .env и заполните его.'
}

function Show-Menu {
    Write-Host ''
    Write-Host 'Доступные шаблоны правил:' -ForegroundColor Cyan
    for ($i = 0; $i -lt $templates.Count; $i++) {
        $t = $templates[$i]
        $n = $i + 1
        $d = $descriptions[$t]
        if ($d) { $d = '— ' + $d } else { $d = '' }
        Write-Host ('  {0,2}. {1,-22} {2}' -f $n, $t, $d)
    }
    Write-Host ''
    $answer = Read-Host 'Введите номер шаблона (Enter — отмена)'
    if ([string]::IsNullOrWhiteSpace($answer)) { return $null }
    $idx = 0
    if (-not [int]::TryParse($answer, [ref]$idx) -or $idx -lt 1 -or $idx -gt $templates.Count) {
        throw "Нет такого пункта: $answer"
    }
    return $templates[$idx - 1]
}

if ([string]::IsNullOrWhiteSpace($Name)) {
    $Name = Show-Menu
    if ([string]::IsNullOrWhiteSpace($Name)) {
        Write-Host 'Отменено.' -ForegroundColor Yellow
        return
    }
}

if (-not $templates.Contains($Name)) {
    throw "Шаблон '$Name' не найден. Доступны: $($templates -join ', ')"
}

# --- обновляем CONFIG в .env (UTF-8 без BOM) ---
$text = [System.IO.File]::ReadAllText($envFile, [System.Text.Encoding]::UTF8)
if ($text -match '(?m)^\s*CONFIG=') {
    $text = [regex]::Replace($text, '(?m)^\s*CONFIG=.*$', "CONFIG=$Name")
} else {
    $text = $text.TrimEnd() + "`r`n`r`n# Выбранный шаблон правил`r`nCONFIG=$Name`r`n"
}
[System.IO.File]::WriteAllText($envFile, $text, (New-Object System.Text.UTF8Encoding($false)))

Write-Host ''
Write-Host "Шаблон: $Name" -ForegroundColor Green
Write-Host "CONFIG записан в $envFile"

if ($NoRestart) {
    Write-Host 'Перезапуск пропущен (-NoRestart). Выполните: docker compose up -d --force-recreate mihomo'
    return
}

Push-Location $root
try {
    Write-Host 'Пересоздаю контейнер mihomo...' -ForegroundColor Cyan
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    docker compose up -d --force-recreate mihomo 2>&1 | ForEach-Object { Write-Host $_ }
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($code -ne 0) { throw "docker compose завершился с кодом $code" }

    Write-Host 'Ожидаю готовности...' -ForegroundColor Cyan
    $ok = $false
    for ($i = 0; $i -lt 45; $i++) {
        Start-Sleep -Seconds 1
        $hasHealth = (docker inspect -f '{{if .State.Health}}yes{{else}}no{{end}}' mihomo 2>$null)
        $status    = (docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' mihomo 2>$null)
        if ($hasHealth -eq 'yes') {
            if ($status -eq 'healthy')   { $ok = $true; break }
            if ($status -eq 'unhealthy') { break }
        } elseif ($status -eq 'running') {
            $ok = $true; break
        }
    }

    if ($ok) {
        Write-Host 'Готово. Панель: http://127.0.0.1:9090/ui/' -ForegroundColor Green
        Write-Host 'Прокси:  http://127.0.0.1:1080'
        Write-Host 'Если прокси не отвечает: панель → Proxies → SELECTOR → DIRECT.' -ForegroundColor DarkGray
    } else {
        Write-Host 'Контейнер запущен, но ещё не healthy. Проверьте: docker logs mihomo' -ForegroundColor Yellow
    }
} finally {
    Pop-Location
}
