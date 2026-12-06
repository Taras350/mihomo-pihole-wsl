# mihomo + Pi-hole для Docker Desktop / WSL2

Стек из двух контейнеров для Windows:

- **mihomo** — локальный HTTP + SOCKS5 прокси на `127.0.0.1:1080` и веб-панель на `127.0.0.1:9090`;
- **Pi-hole** — DNS-блокировщик рекламы на `127.0.0.1:53` и веб-панель на `127.0.0.1:8080`.

mihomo берётся готовым образом [wiktorbgu/mihomo-mikrotik](https://hub.docker.com/r/wiktorbgu/mihomo-mikrotik), Pi-hole — официальным `pihole/pihole`. **Ничего не собирается и не публикуется в registry:** репозиторий — это compose-файл, конфигурация и документация. Всё, что нужно, задаётся переменными окружения.

**С чего начать**

- **Docker Desktop на Windows:** [быстрый старт в PowerShell](#быстрый-старт).
- **Docker Engine внутри WSL2:** [пошаговая инструкция для Ubuntu](docs/wsl-docker-engine.md).
- Стек уже запущен? [Выбор шаблона](#шаблоны-правил) · [Настройка DNS в Windows](#dns-для-windows) · [Диагностика](#диагностика).

## Архитектура

```text
┌──────────────────────────── Docker Desktop / WSL2 ────────────────────────────┐
│                                                                                │
│  ┌──────────────┐      DNS       ┌──────────────┐      DNS      ┌───────────┐  │
│  │   mihomo     │ ─────────────▶ │   Pi-hole    │ ────────────▶ │ upstream  │  │
│  │ :1080 proxy  │                │   :53 DNS    │               │ 1.1.1.1   │  │
│  │ :9090 UI     │                │   :8080 UI   │               └───────────┘  │
│  └──────┬───────┘                └──────┬───────┘                              │
│         │ published                     │ published                           │
└─────────┼───────────────────────────────┼──────────────────────────────────────┘
          │                               │
     127.0.0.1:1080                  127.0.0.1:53
     127.0.0.1:9090                  127.0.0.1:8080
```

Запрос идёт так: приложение → прокси mihomo → mihomo спрашивает домен у Pi-hole → Pi-hole фильтрует рекламу и спрашивает upstream. Поэтому блокировка работает и для трафика через прокси.

DNS-листенер самого mihomo отключён (`DNS_LISTEN=""`), порт 53 принадлежит только Pi-hole.

## Требования

- Windows 10/11, Docker Desktop с бэкендом WSL2 **или** Docker Engine внутри WSL
  (см. [docs/wsl-docker-engine.md](docs/wsl-docker-engine.md)).
- Свободные порты: `53/tcp`, `53/udp`, `1080`, `8080`, `9090`.

Проверка портов и состояния Docker:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\check-ports.ps1
```

## Быстрый старт

Откройте PowerShell. Если проект ещё не скачан, клонируйте его:

```powershell
git clone https://github.com/Taras350/mihomo-pihole-wsl.git
cd mihomo-pihole-wsl
```

Без Git: **Code → Download ZIP** на странице репозитория, затем распакуйте архив
и откройте PowerShell в папке с `docker-compose.yml`.

Для первого запуска создайте `.env` и задайте `PIHOLE_PASSWORD`.
`SRV1` и `SUB1` нужны, если хотите использовать удалённые прокси-узлы.

```powershell
Copy-Item .env.example .env
notepad .env
docker compose up -d
docker compose ps
```

Проверка:

```powershell
curl.exe -x http://127.0.0.1:1080 https://ifconfig.me
curl.exe -x socks5h://127.0.0.1:1080 https://ifconfig.me
nslookup example.com 127.0.0.1
```

Первые две команды проверяют HTTP- и SOCKS5-прокси; `nslookup` проверяет,
что Pi-hole отвечает на DNS-запросы. Чтобы убедиться, что DNS-запрос через SOCKS5
дошёл до Pi-hole, откройте **Query Log** и найдите запрошенный домен. Если ответа
нет, попробуйте домен, который ещё не запрашивали: mihomo может использовать кэш.

Панели:

- Pi-hole — <http://127.0.0.1:8080/admin>, пароль из `PIHOLE_PASSWORD`;
- mihomo — <http://127.0.0.1:9090/ui>, секрет из `data/.ui_secret` (создаётся при первом запуске).

Если панель mihomo отдаёт 404, задайте в `.env` ссылку на UI и перезапустите:

```dotenv
EXTERNAL_UI_URL='https://github.com/Zephyruso/zashboard/releases/latest/download/dist.zip'
```

```powershell
docker compose up -d mihomo
```

## Запуск в WSL без Docker Desktop

Стек можно поднять на Docker Engine, установленном прямо в WSL. Docker Desktop
при этом не нужен. При включённом пробросе localhost Windows может обращаться
к прокси и веб-панелям через `127.0.0.1`. DNS из Windows проверяйте отдельно:
доступ к веб-панелям по TCP не означает, что работает DNS по UDP.

Полная пошаговая инструкция: **[docs/wsl-docker-engine.md](docs/wsl-docker-engine.md)** —
установка WSL и Docker Engine, откуда скачать проект и куда его положить,
настройка `.env`, проверка, автозапуск и типовые ошибки.

Короткая версия (внутри WSL):

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
# выйти и зайти в WSL заново

git clone https://github.com/Taras350/mihomo-pihole-wsl.git ~/mihomo-pihole-wsl
cd ~/mihomo-pihole-wsl
cp .env.example .env
nano .env          # PIHOLE_PASSWORD, CONFIG, SUB1
docker compose up -d
docker compose ps
```

## Шаблоны правил

В каталоге `templates/` лежат готовые шаблоны конфигурации из проекта
[Viktor45/mh-templates](https://github.com/Viktor45/mh-templates) (лицензия MIT,
ревизия зафиксирована в `templates/SOURCE.md`). Они определяют набор правил
маршрутизации и прокси-групп.

| Шаблон | Размер | Для чего |
|---|---|---|
| `stargate-nano.yaml` | ~19 КБ | минимум правил, самый лёгкий |
| `stargate-mini.yaml` | ~33 КБ | средний набор |
| `stargate-lite.yaml` | ~41 КБ | базовый сбалансированный |
| `stargate.yaml` | ~52 КБ | полный, для тонкой настройки |
| `stargate-area.yaml` | ~42 КБ | отдельные группы по странам |
| `stargate-chain.yaml` | ~46 КБ | цепочки через российские серверы |

Выбор задаётся переменной `CONFIG` в `.env`. Переключать удобнее скриптом —
он сам правит `.env` и пересоздаёт контейнер:

```powershell
.\scripts\use-template.ps1                 # меню со списком
.\scripts\use-template.ps1 stargate-lite.yaml
```

Если PowerShell блокирует запуск скриптов (`ExecutionPolicy`):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\use-template.ps1
```

Для Linux/macOS/WSL есть `./scripts/use-template.sh` с тем же поведением.

Важно: **в самой веб-панели mihomo нет выбора шаблонов** — панель показывает
уже собранный конфиг. Скрипт делает то же, что ручное редактирование `CONFIG`
и `docker compose up -d --force-recreate mihomo`, после чего в панели
появляются новые группы (`SELECTOR`, `AUTO`, страновые и т. п.).

Пока серверы подписки не отвечают (см. раздел «Диагностика»), шаблон будет
пытаться выпускать трафик через недоступный узел. В этом случае откройте
панель → **Proxies** → группа **SELECTOR** → выберите **DIRECT**. Выбор
запоминается (`STORE_SELECTED=true`) и переживает перезапуск. Когда узлы
заработают, там же верните **AUTO**.

Шаблоны `stargate-area.yaml` и `stargate-chain.yaml` используют скрипты из
`area/user_sh` и `chain/user_sh`. Они копируются автоматически и срабатывают
только при совпадении `CONFIG`, поэтому конфликтов нет.

## Переменные окружения

| Переменная | По умолчанию | Назначение |
|---|---|---|
| `MIHOMO_IMAGE` | `wiktorbgu/mihomo-mikrotik:latest` | образ mihomo, можно закрепить версию |
| `PIHOLE_IMAGE` | `pihole/pihole:latest` | образ Pi-hole |
| `BIND_ADDR` | `127.0.0.1` | адрес публикации прокси и DNS |
| `MIXED_PORT` | `1080` | HTTP + SOCKS5 прокси |
| `UI_PORT` | `9090` | API и панель mihomo |
| `LOG_LEVEL` | `info` | уровень логов mihomo |
| `CONFIG` | `default_config.yaml` | выбранный шаблон правил из `templates/` |
| `DNS_NAMESERVER` | `10.89.0.2` | резолвер mihomo — Pi-hole по IP |
| `DNS_DEFAULT_NAMESERVER` | `127.0.0.11` | bootstrap-резолвер (Docker DNS) |
| `DNS_PROXY_SERVER_NAMESERVER` | `1.1.1.1` | резолвер имён прокси-серверов |
| `DNS_RESPECT_RULES` | `false` | DNS к Pi-hole идёт напрямую |
| `STACK_SUBNET` | `10.89.0.0/24` | подсеть стека |
| `PIHOLE_IP` | `10.89.0.2` | статический IP Pi-hole |
| `PIHOLE_PASSWORD` | — | пароль панели Pi-hole (обязателен) |
| `PIHOLE_DNS_PORT` | `53` | внешний DNS-порт Pi-hole |
| `PIHOLE_WEB_PORT` | `8080` | панель Pi-hole |
| `PIHOLE_UPSTREAM_DNS` | `1.1.1.1;8.8.8.8` | upstream Pi-hole через `;` |
| `PIHOLE_DNS_LISTENING_MODE` | `ALL` | нужно для Docker bridge-сети |
| `TZ` | `Europe/Moscow` | часовой пояс контейнеров |
| `SRV1`, `SUB1`, … | — | серверы и подписки mihomo |
| `UI_SECRET` | авто | секрет панели mihomo |

`scripts/desktop-init.sh` — небольшой оригинальный слой для Docker Desktop: убирает CRLF из `data/awg/*.conf`, создаёт `data/.ui_secret` и передаёт управление штатному `entrypoint.sh` образа. Логика upstream не копируется и не изменяется.

## Как mihomo использует Pi-hole

```dotenv
DNS_NAMESERVER=10.89.0.2
DNS_DEFAULT_NAMESERVER=127.0.0.11
DNS_PROXY_SERVER_NAMESERVER=1.1.1.1
DNS_RESPECT_RULES=false
```

- `10.89.0.2` — статический IP Pi-hole в сети стека (задан в `docker-compose.yml`). mihomo надёжно работает с IP-адресом резолвера, а не с именем контейнера;
- `127.0.0.11` — встроенный DNS Docker, нужен только для bootstrap;
- `DNS_RESPECT_RULES=false` — запросы к Pi-hole идут напрямую, а не через цепочку прокси;
- `depends_on: service_healthy` — mihomo стартует после готовности Pi-hole;
- `DNS_PROXY_SERVER_NAMESERVER` резолвит имена самих прокси-серверов напрямую, чтобы не было петли.

Подсеть `10.89.0.0/24` выбрана, чтобы не пересекаться с типичными `172.17–172.31`. Если она конфликтует с вашей сетью или VPN, поменяйте одновременно `STACK_SUBNET`, `PIHOLE_IP` и `DNS_NAMESERVER`, затем пересоздайте стек:

```powershell
docker compose down
docker compose up -d
```

Если блокировка через прокси не нужна, поставьте `DNS_NAMESERVER=1.1.1.1` — стек продолжит работать.

Pi-hole отправляет запросы upstream напрямую. DNS через прокси (DoH/DoT) — отдельная задача: можно поднять `cloudflared`/`dnscrypt-proxy` и указать его как upstream Pi-hole.

## DNS для Windows

Только этот ПК:

```powershell
Get-NetAdapter
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 127.0.0.1
# вернуть автоматически:
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ResetServerAddresses
```

Вся домашняя сеть: `BIND_ADDR=0.0.0.0` публикует и DNS, и прокси.
Разрешите в брандмауэре для частной сети только `53/tcp` и `53/udp`,
а в DHCP роутера укажите IP этого ПК как DNS. См. также
[доступ из локальной сети](#доступ-из-локальной-сети).

> Не открывайте 53 в интернет — это открытый резолвер и риск DNS-амплификации.

## DNS для WSL

Предпочтительно зеркальный режим сети (Windows 11 22H2+). В `%UserProfile%\.wslconfig`:

```ini
[wsl2]
networkingMode=mirrored
```

Затем `wsl --shutdown`. В WSL:

```ini
# /etc/wsl.conf
[network]
generateResolvConf = false
```

```text
# /etc/resolv.conf
nameserver 127.0.0.1
```

В NAT-режиме `127.0.0.1` указывает на саму WSL, поэтому используйте IP шлюза WSL (адрес Windows в виртуальной сети).

## Порт 53 занят

Самая частая причина на Windows — служба **SharedAccess** (Internet Connection Sharing):

```powershell
Get-NetUDPEndpoint -LocalPort 53
Get-NetTCPConnection -LocalPort 53 -State Listen
Get-CimInstance Win32_Service -Filter "ProcessId=<PID>" | Select-Object Name,DisplayName
```

Если это ICS:

```powershell
Stop-Service SharedAccess
Set-Service SharedAccess -StartupType Manual
```

⚠️ Отключится «Общий доступ к подключению к Интернету» и мобильный хот-спот, если они используются. Альтернатива — любой свободный порт, например `PIHOLE_DNS_PORT=15353` (порт 5353 часто занят mDNS), но системный DNS Windows на нестандартный порт переключить нельзя.

## Доступ из локальной сети

По умолчанию всё слушает `127.0.0.1`. При `BIND_ADDR=0.0.0.0` становятся доступны прокси (`1080`) и DNS (`53`), панели остаются на localhost.

В upstream-шаблоне **нет авторизации прокси**, поэтому открывать `1080` в LAN не рекомендуется. Если это всё же нужно, заведите собственный конфиг:

```dotenv
CONFIG=config.yaml
```

и положите файл `data/config.yaml` (тогда `envsubst` не применяется — все значения пишутся вручную). В нём можно добавить:

```yaml
authentication:
  - "user:long-password"
```

## Обновление

```powershell
docker compose pull
docker compose up -d
```

Для воспроизводимости закрепите версии в `.env`:

```dotenv
MIHOMO_IMAGE=wiktorbgu/mihomo-mikrotik:v1.19.34
PIHOLE_IMAGE=pihole/pihole:2026.01.0
```

## Диагностика

```powershell
docker compose ps
docker compose logs -f
docker compose logs -f mihomo
docker compose logs -f pihole
```

- **В логах mihomo `nft`/`iptables`/`apk`** — upstream-entrypoint рассчитан на MikroTik; в Docker Desktop эти шаги не нужны и безвредны.
- **`Listener tun-in listen err`** — upstream включает TUN-листенер; в Docker Desktop нет `/dev/net/tun`, на работу прокси это не влияет.
- **`dial udp ...: no such device`** — сменились IP или подсеть: проверьте, что `PIHOLE_IP` и `DNS_NAMESERVER` совпадают, затем `docker compose down && docker compose up -d`.
- **Pi-hole unhealthy** — чаще всего занят порт 53 или не задан `PIHOLE_PASSWORD`.
- **mihomo не стартует** — проверьте, что Pi-hole healthy.
- **Панель mihomo 404** — задайте `EXTERNAL_UI_URL`.
- **Прокси не работает** — `curl.exe -x http://127.0.0.1:1080 https://ifconfig.me` и `docker compose logs mihomo`.
- **WSL не видит localhost** — включите `networkingMode=mirrored` и выполните `wsl --shutdown`.
- **`data/` принадлежит root** — `sudo chown -R $USER:$USER data` внутри WSL.

## Безопасность

- Прокси, DNS и панели по умолчанию доступны только с этого ПК.
- `.env`, `data/` и `pihole/etc-pihole/` исключены из git.
- Секрет панели mihomo хранится в `data/.ui_secret`; не коммитьте `data/`.
- Никогда не публикуйте `53`, `1080`, `9090` в интернет.

## Лицензии

Код этого репозитория (compose, скрипты, документация) — MIT, см. [LICENSE](LICENSE).

Стек использует стороннее ПО, которое не входит в репозиторий и загружается как образы:

- [mihomo](https://github.com/MetaCubeX/mihomo) — GPL-3.0;
- [wiktorbgu/mihomo-mikrotik](https://hub.docker.com/r/wiktorbgu/mihomo-mikrotik) — базовый образ и entrypoint (у upstream не указана лицензия, поэтому файлы проекта не копируются в этот репозиторий);
- [Pi-hole](https://github.com/pi-hole/pi-hole) — MIT.

Подробности — в [NOTICE](NOTICE).
