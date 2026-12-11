# Omnia

Личное приложение «всё в одном» для iPhone (iOS 27): расписание пар, задачи и домашка,
входящие, диктофон с расшифровкой через Groq, виджеты. Mac-клиент и свой сервер на Linux — следующие этапы.

## Установка через SideStore

- **Автообновления:** в SideStore → Sources → `+` → `https://github.com/lscreapl/omnia/releases/download/latest/source.json`
- **Вручную:** скачать [Omnia.ipa](https://github.com/lscreapl/omnia/releases/download/latest/Omnia.ipa) и открыть в SideStore.

Каждый пуш в `main` собирает новую версию `0.1.<номер сборки>` (GitHub Actions, `xcode-27`).
App ID два: приложение и одно расширение со всеми виджетами.

## Устройство

```
project.yml                 XcodeGen: OmniaApp + OmniaWidgets (одна WidgetBundle)
OmniaApp/                   SwiftUI, по папке на модуль: Home, Schedule, Tasks, Inbox, Voice, Weather, Settings
OmniaWidgets/               WidgetKit, читает только WidgetSnapshot из App Group
Packages/OmniaKit/
  OmniaDomain/              чистый Swift: LocalDay, сетка звонков, ScheduleEngine, импорт v1, WidgetSnapshot
  OmniaData/                SwiftData (SchemaV1), App Group, файлы записей, Keychain
  OmniaServices/            Groq (whisper-large-v3-turbo + LLM), позже Open-Meteo
```

- У каждой конкретной пары стабильный `LessonOccurrence.id` (детерминированный из правила и даты).
  Домашка и посещаемость ссылаются на него и переживают переносы.
- Простой режим: бесконечная неделя (или А/Б), экземпляры сохраняются при первой правке.
  Семестр: даты начала/конца, выходные, все пары создаются сразу.
- Импорт: кнопка «Скопировать инструкцию для ИИ» → отправить любому чат-боту с фото расписания →
  вставить ответ. Формат описан в `AIInstructions.swift`.
- Данные только локально (бесплатный Apple ID не даёт CloudKit). Экспорт — в Настройках.

## Разработка без Mac

```
cd Packages/OmniaKit && swift test     # доменная логика, работает на Linux
xcodegen generate                      # на macOS, проект не хранится в git
```

## Свой сервер и Omnia для Mac

- `Server/` — сервер на Swift (Hummingbird) для Linux: телефон отправляет на него архив, Mac читает. Запуск и Docker — в [Server/README.md](Server/README.md). Готовый бинарник: релиз `server-latest`.
- `OmniaMac/` — Omnia для Mac (macOS 27): неделя расписания, задачи, входящие, расшифровки и сводки записей. Сборка: релиз `mac-latest` (`Omnia-mac.zip`). После распаковки один раз: `xattr -dr com.apple.quarantine /Applications/Omnia.app`.
- На телефоне: Настройки → Свой сервер → адрес и токен → «Отправить на сервер» (или «Отправлять автоматически»). На Mac: Omnia → Настройки (⌘,) → тот же адрес и токен.
