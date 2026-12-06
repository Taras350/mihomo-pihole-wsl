# Шаблоны правил

Каталог содержит шаблоны конфигурации mihomo из проекта
[Viktor45/mh-templates](https://github.com/Viktor45/mh-templates).

- Лицензия: MIT (см. `LICENSE` в этом каталоге).
- Автор: Viktor45 и участники проекта.
- Зафиксированный коммит: `4383b75a00e8a95433516d069dd225851f714c00`
  (загружено 2026-12-06).
- Оригинальная документация: `UPSTREAM-README.md`.

## Состав

| Файл | Назначение |
|---|---|
| `stargate-nano.yaml` | самый лёгкий шаблон, минимум правил |
| `stargate-mini.yaml` | средний набор правил |
| `stargate-lite.yaml` | базовый сбалансированный набор |
| `stargate.yaml` | полный набор для тонкой настройки |
| `area/stargate-area.yaml` | группы по странам |
| `area/user_sh/stargate-area.sh` | генератор стран для `stargate-area.yaml` |
| `chain/stargate-chain.yaml` | цепочки через российские серверы |
| `chain/user_sh/stargate-chain.sh` | генератор цепочек для `stargate-chain.yaml` |
| `rules/ai-dev.yaml` | payload правил для ИИ-сервисов |

## Как это работает

Штатный `entrypoint.sh` образа берёт шаблон из `/etc/mihomo/template/$CONFIG`,
подставляет переменные окружения (`envsubst`) и запускает mihomo с готовым
конфигом `/etc/mihomo/$CONFIG`.

`scripts/desktop-init.sh` перед запуском копирует выбранный шаблон из этого
каталога в `data/template/`, а `user_sh`-скрипты — в `data/user_sh/`.
Скрипты сами проверяют `$CONFIG` и срабатывают только для своего шаблона,
поэтому копировать можно все сразу.

Выбор шаблона задаётся переменной `CONFIG` в `.env`. Удобнее использовать
скрипт:

```powershell
.\scripts\use-template.ps1
```

или

```powershell
.\scripts\use-template.ps1 stargate-lite.yaml
```

## Обновление

```powershell
# посмотреть актуальный коммит
curl.exe -s https://api.github.com/repos/Viktor45/mh-templates/commits/main

# скачать файлы нужной ревизии
curl.exe -fsSL -o templates\stargate-lite.yaml `
  https://raw.githubusercontent.com/Viktor45/mh-templates/<commit>/stargate-lite.yaml
```

После обновления зафиксируйте новый коммит в этом файле.
