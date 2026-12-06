# Запуск в WSL с Docker Engine внутри WSL

Инструкция для варианта, когда Docker работает **внутри WSL**, а не через
Docker Desktop. Ничего собирать не нужно: используются готовые образы
`wiktorbgu/mihomo-mikrotik` и `pihole/pihole`, а репозиторий содержит только
compose-файл, конфигурацию и скрипты.

Схема:

```text
Windows
└── WSL2 (Ubuntu)
    ├── dockerd  ← systemd, автозапуск
    ├── mihomo   127.0.0.1:1080 (HTTP+SOCKS5), 127.0.0.1:9090 (панель)
    └── pihole   127.0.0.1:53 (DNS), 127.0.0.1:8080 (панель)
```

Через проброс localhost в WSL2 прокси и веб-панели доступны из Windows по
`127.0.0.1`. Доступ к DNS по UDP зависит от режима сети WSL. Перед сменой
системного DNS проверьте из PowerShell: `nslookup example.com 127.0.0.1`.

## Что понадобится

| Что | Откуда | Куда |
|---|---|---|
| WSL2 + Ubuntu | `wsl --install -d Ubuntu` или Microsoft Store | системный компонент Windows |
| Docker Engine + Compose | пакеты `docker.io` и `docker-compose-v2` из репозитория Ubuntu | внутри WSL, ставится apt |
| Проект | `git clone` или ZIP с GitHub | домашний каталог WSL, например `~/mihomo-pihole-wsl` |
| Ссылка на подписку | у вашего провайдера | только в `~/mihomo-pihole-wsl/.env` |
| Пароль Pi-hole | придумываете сами | только в `.env` |

Docker Desktop для этого варианта **не нужен**.

Диск: около 1,5 ГБ под образы и данные.

---

## 1. Установить WSL и Ubuntu

В PowerShell от имени администратора (один раз):

```powershell
wsl --install -d Ubuntu
wsl --update
```

Перезагрузите Windows, если установщик попросит. Затем проверьте:

```powershell
wsl -l -v
```

Должна быть строка `Ubuntu` в состоянии `Running` или `Stopped`, версия `2`.

Если Ubuntu уже стоит, просто откройте её из меню «Пуск» или выполните:

```powershell
wsl -d Ubuntu
```

Дальнейшие команды выполняются **внутри WSL**, если не указано иное.

## 2. Проверить systemd

Docker в WSL должен управляться через systemd:

```bash
cat /etc/wsl.conf
```

Ожидается:

```ini
[boot]
systemd=true
```

Если строки `systemd=true` нет, добавьте её:

```bash
sudo tee /etc/wsl.conf >/dev/null <<'EOF'
[boot]
systemd=true
EOF
```

Затем в PowerShell:

```powershell
wsl --shutdown
wsl -d Ubuntu
```

Проверка внутри WSL:

```bash
ps -p 1 -o comm=
```

Должно быть `systemd`.

## 3. Установить Docker Engine в WSL

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

`docker.io` — это и есть Docker Engine (без Docker Desktop).
`docker-compose-v2` — плагин, который даёт команду `docker compose`.

Чтобы применилась группа `docker`, выйдите из WSL и зайдите снова:

```bash
exit
```

```powershell
wsl -d Ubuntu
```

Проверка:

```bash
docker --version
docker compose version
docker run --rm hello-world
```

Если `docker-compose-v2` не нашёлся (старый выпуск Ubuntu), поставьте
`docker-compose` и используйте `docker-compose` вместо `docker compose`:

```bash
sudo apt install -y docker-compose
```

## 4. Скачать проект

Проект лучше держать в домашнем каталоге WSL (`~/`), а не в `/mnt/c/...`:
на DrvFs медленнее ввод-вывод и файлы получают неудобного владельца.

### Вариант A — git (рекомендуется)

```bash
sudo apt install -y git
git clone https://github.com/Taras350/mihomo-pihole-wsl.git ~/mihomo-pihole-wsl
cd ~/mihomo-pihole-wsl
```

Обновление потом: `git pull`.

### Вариант B — ZIP с GitHub

1. Откройте <https://github.com/Taras350/mihomo-pihole-wsl>.
2. **Code → Download ZIP**.
3. Сохраните файл, например, в `C:\Users\<имя>\Downloads\mihomo-pihole-wsl-main.zip`.
4. В WSL распакуйте и переименуйте каталог:

```bash
sudo apt install -y unzip
cd ~
unzip -q /mnt/c/Users/<имя>/Downloads/mihomo-pihole-wsl-main.zip
rm -rf ~/mihomo-pihole-wsl
mv mihomo-pihole-wsl-main mihomo-pihole-wsl
cd ~/mihomo-pihole-wsl
```

ZIP из GitHub называется `mihomo-pihole-wsl-main`, потому что ветка `main`.

Проверьте, что на месте основные файлы:

```bash
ls -1
```

Ожидается `docker-compose.yml`, `.env.example`, `scripts`, `templates` и т. д.

## 5. Создать `.env`

```bash
cp .env.example .env
nano .env
```

Минимум, что нужно поменять:

```dotenv
BIND_ADDR=127.0.0.1
PIHOLE_PASSWORD='длинный-пароль-для-панели-pihole'
PIHOLE_DNS_PORT=53
CONFIG=stargate.yaml

SUB1='https://provider.example/sub/xxxxxxxx'
```

Пояснения:

- `PIHOLE_PASSWORD` — пароль панели Pi-hole. Сгенерировать:
  `openssl rand -base64 24`.
- `PIHOLE_DNS_PORT=53` — внутри WSL порт 53 свободен, systemd-resolved
  слушает только `127.0.0.53`.
- `CONFIG` — шаблон правил. `default_config.yaml` — штатный, либо один из
  `stargate-*.yaml` (см. раздел «Шаблоны» ниже).
- `SUB1` — ссылка на подписку. **Только в `.env`**, в кавычках-апострофах,
  чтобы `$`, `#` и `&` не интерпретировались. `.env` в `.gitignore` и в
  GitHub не попадает.

Сохранить в `nano`: `Ctrl+O`, `Enter`, `Ctrl+X`.

Проверить, что секреты не уйдут в git:

```bash
git check-ignore -v .env
```

## 6. Запустить стек

```bash
cd ~/mihomo-pihole-wsl
docker compose up -d
docker compose ps
```

Первый запуск скачивает образы (~250 МБ). `pihole` должен стать `healthy`,
после этого стартует `mihomo` (в compose это `depends_on: service_healthy`).

Ожидаемый результат:

```text
NAME      STATUS
mihomo    Up ... (healthy)   127.0.0.1:1080->1080/tcp, 127.0.0.1:9090->9090/tcp
pihole    Up ... (healthy)   127.0.0.1:53->53/tcp, 127.0.0.1:53->53/udp, 127.0.0.1:8080->80/tcp
```

## 7. Проверить, что всё работает

Прокси:

```bash
curl -x http://127.0.0.1:1080 https://ifconfig.me
curl -x socks5h://127.0.0.1:1080 https://ifconfig.me
```

Оба запроса должны вернуть IP выхода, а не ошибку.

DNS:

```bash
getent hosts example.com
```

Если хотите `dig`/`nslookup`:

```bash
sudo apt install -y dnsutils
dig +short example.com @127.0.0.1
```

Панели:

| Что | Адрес |
|---|---|
| mihomo | <http://127.0.0.1:9090/ui> |
| Pi-hole | <http://127.0.0.1:8080/admin> |

Секрет панели mihomo создаётся при первом запуске:

```bash
sudo cat data/.ui_secret
```

Из Windows те же адреса открываются как `http://127.0.0.1:...`, потому что
localhost в WSL2 пробрасывается. Проверка из PowerShell:

```powershell
curl.exe -x http://127.0.0.1:1080 https://ifconfig.me
```

## 8. Выбрать шаблон правил

Список шаблонов и их назначение — в [README](../README.md#шаблоны-правил).
Переключение в WSL:

```bash
cd ~/mihomo-pihole-wsl
chmod +x scripts/use-template.sh
./scripts/use-template.sh                 # меню
./scripts/use-template.sh stargate.yaml   # сразу по имени
```

Скрипт правит `CONFIG` в `.env` и пересоздаёт только контейнер `mihomo`.

Вручную то же самое:

```bash
sed -i 's/^CONFIG=.*/CONFIG=stargate.yaml/' .env
docker compose up -d --force-recreate mihomo
```

После переключения обновите панель: в ней появятся новые группы.

## 9. Выбрать узел в панели

Откройте <http://127.0.0.1:9090/ui> → **Proxies** → группа **SELECTOR**:

- **AUTO** — автовыбор живого узла подписки;
- **DIRECT** — напрямую, без прокси.

Если серверы подписки недоступны, шаблон будет пытаться выйти через мёртвый
узел и прокси перестанет отвечать. В этом случае выберите **DIRECT** — выбор
запоминается (`STORE_SELECTED=true`) и переживает перезапуск. Когда узлы
оживут, верните **AUTO**.

## 10. Ежедневные команды

```bash
cd ~/mihomo-pihole-wsl

docker compose up -d          # поднять / применить изменения
docker compose down           # остановить и удалить контейнеры (данные остаются)
docker compose restart mihomo # перезапустить только прокси
docker compose ps             # статус
docker compose logs -f mihomo # логи прокси
docker compose logs -f pihole # логи DNS
```

Обновление образов:

```bash
docker compose pull
docker compose up -d
```

Обновление проекта из git:

```bash
cd ~/mihomo-pihole-wsl
git pull
docker compose up -d
```

## 11. Автозапуск

`docker` включён в systemd (`systemctl is-enabled docker` → `enabled`), а у
контейнеров стоит `restart: unless-stopped`. Поэтому после запуска WSL стек
поднимется сам.

WSL не стартует вместе с Windows автоматически. Проще всего запускать его
ярлыком или командой из PowerShell:

```powershell
wsl.exe -d Ubuntu -u root -e true
```

Этого достаточно, чтобы WSL (а с ним systemd и Docker) поднялся в фоне.

## 12. Если что-то не работает

| Симптом | Причина и решение |
|---|---|
| `permission denied` на `/var/run/docker.sock` | Пользователь не в группе `docker`. Выполните `sudo usermod -aG docker $USER`, затем `exit` и зайдите в WSL снова. |
| `docker: command not found` | Перезайдите в WSL. Если раньше использовался Docker Desktop, его шим мог остаться в `PATH` — проверьте `command -v docker` (должно быть `/usr/bin/docker`) и выполните `hash -r`. |
| Ошибка `The command 'docker' could not be found in this WSL 2 distro` | Это сообщение от шима Docker Desktop. Убедитесь, что установлен пакет `docker.io` и `/usr/bin/docker` стоит раньше в `PATH`; после установки перезайдите в WSL. |
| Порты `1080/8080/9090` заняты | Рядом запущен стек из Docker Desktop. Остановите его: `docker.exe compose down` (из каталога проекта на Windows) или закройте Docker Desktop. |
| `Pi-hole unhealthy`, в логах `DNS resolution is currently unavailable` | Устаревший каталог `pihole/etc-pihole` от другого движка/сети. Пересоздайте данные: `docker compose down && sudo rm -rf pihole/etc-pihole/* && docker compose up -d`. |
| `Permission denied` на файлах в `data/` | Файлы созданы контейнером от root. Либо `sudo chown -R $USER:$USER data`, либо смотрите их через `sudo`. |
| Порт 53 занят | Проверьте: `sudo ss -lntup \| grep ':53 '`. `systemd-resolved` на `127.0.0.53` не мешает. Если занят `0.0.0.0:53`, отключите stub-листенер (`DNSStubListener=no` в `/etc/systemd/resolved.conf`) или поставьте `PIHOLE_DNS_PORT=15353`. |
| Прокси не отвечает | В панели выберите **SELECTOR → DIRECT**, затем проверьте `docker compose logs -f mihomo`. |
| Медленно работают файлы | Проект лежит на `/mnt/c` или `/mnt/d`. Перенесите в `~/mihomo-pihole-wsl`. |
| Из Windows не открывается `127.0.0.1:9090` | Проверьте, что WSL запущен и контейнер `mihomo` в статусе `healthy`. При нестандартном `.wslconfig` включите `localhostForwarding=true`. |

Логи полностью:

```bash
docker compose logs --tail=100
```

## 13. Полная остановка

```bash
cd ~/mihomo-pihole-wsl
docker compose down
```

Данные останутся в `data/` и `pihole/etc-pihole/`. Полностью выключить WSL:

```powershell
wsl --shutdown
```

Чтобы удалить и данные (необратимо):

```bash
cd ~/mihomo-pihole-wsl
docker compose down
sudo rm -rf data pihole/etc-pihole
```
