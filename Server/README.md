# Omnia server

Маленький сервер-посредник: телефон отправляет на него архив (расписания, задачи, входящие, тексты записей),
Mac-версия читает его. Хранит последний архив и 20 предыдущих копий на диске. Swift 6.3 + Hummingbird, Linux.

## Запуск

```sh
cd Server
swift build -c release
OMNIA_TOKEN=длинный-токен .build/release/omnia-server
```

Или Docker (из корня репозитория):

```sh
docker build -f Server/Dockerfile -t omnia-server .
docker run -d --name omnia -p 8080:8080 -v omnia-data:/data -e OMNIA_TOKEN=длинный-токен omnia-server
```

Готовый бинарник для Linux x86_64 собирает CI: релиз `server-latest`, файл `omnia-server-linux-x86_64`.
Для systemd есть `deploy/omnia-server.service`.

| Переменная | По умолчанию | |
|---|---|---|
| `OMNIA_HOST` | `0.0.0.0` | адрес |
| `OMNIA_PORT` | `8080` | порт |
| `OMNIA_DATA` | `./omnia-data` | папка с архивами |
| `OMNIA_TOKEN` | — | если задан, все `/v1` требуют `Authorization: Bearer <токен>` |
| `OMNIA_HISTORY` | `20` | сколько старых копий хранить |
| `OMNIA_MAX_MB` | `64` | предел размера архива |

На телефоне: Настройки → Свой сервер → адрес (`http://192.168.1.10:8080`) и токен → «Отправить на сервер».
На Mac: Omnia для Mac → Настройки → тот же адрес и токен.

Сервер без TLS: в локальной сети этого достаточно. Снаружи ставь его за reverse proxy с HTTPS (Caddy, nginx)
или используй Tailscale.

## API

- `GET /health` → `ok`
- `GET /` → текстовый статус
- `PUT /v1/archive` — тело: JSON `omnia.archive` v1 (см. `OmniaKit/Sources/OmniaDomain/Sync/OmniaArchive.swift`),
  ответ: `ArchiveInfo`. Не архив → 422, слишком большой → 413.
- `GET /v1/archive` — последний архив, с `ETag`; `If-None-Match` → 304.
- `GET /v1/archive/info` — `ArchiveInfo` (когда, с какого устройства, размер, etag).
