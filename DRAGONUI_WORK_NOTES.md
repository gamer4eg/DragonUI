# DragonUI — рабочие заметки

Сводка по совместной работе над аддоном DragonUI для WoW 7.3.5 (клиент Evermoon / Tauri, ruRU).
Файл нужен как память проекта: что менялось, почему так, где смотреть код и что ещё не проверено.

---

## 1. Что это за проект

- Папка проекта: `F:\С яблока\скрипты\Нейрослоп\DragonUI`
  - `DragonUI/` — сам аддон (то, что уходит в игру)
  - `DragonUI_Options/` — вторая часть аддона (опции)
  - `.cloud-attachments/`, `.freebuff/` — служебные папки, **в релиз не берём**
- Живая копия в игре: `C:\Tauri-legion\ruRU\Interface\AddOns\DragonUI`
- Точка входа: `DragonUI/DragonUI.toc`, ядро — `DragonUI/core.lua`, `DragonUI/core/api.lua`
- Модули по фреймам: `DragonUI/modules/unitframes/*.lua` (player, target, target_style, focus, pet, party, boss…)
- Общие бары: `DragonUI/modules/mainbars.lua`
- Настройки по умолчанию: `DragonUI/database.lua`
- Текстуры: `DragonUI/Textures/...`

Стиль кода: локальные функции внутри `afterInit`/`onInit`, хуки через `hooksecurefunc`,
глобальные имена с префиксом `DragonUI_`.

---

## 2. Рабочий процесс (важно)

1. Правки делаем в папке проекта, потом копируем в игру.
2. Синтаксис проверяем скриптом-парсером Lua 5.1:
   `cd /tmp/luacheck && bun check2.mjs "F:/С яблока/скрипты/Нейрослоп/DragonUI"`
   - норма: `files=189 ... common-syntax-errors=0 5.1-only=2` (эти два — известные ложные)
3. Заливка в игру:
   ```bash
   cd "/f/С яблока/скрипты/Нейрослоп/DragonUI/DragonUI"
   T="/c/Tauri-legion/ruRU/Interface/AddOns/DragonUI"
   cp modules/unitframes/target.lua "$T/modules/unitframes/"
   diff -rq . "$T"      # должно быть пусто
   ```
4. **Перезапуск клиента** нужен только если добавлены/удалены/переименованы файлы или
   правился `.toc`. Во всех остальных случаях достаточно `/reload`.
5. Проверка результата — только в клиенте (скрин). Без скрина правка считается непроверенной.

---

## 2.1. Публикация на GitHub

Репозиторий: <https://github.com/gamer4eg/DragonUI> — **публичный**, по умолчанию ветка `main`.
Клон для залива: `F:\С яблока\скрипты\Нейрослоп\My github\DragonUI`
(remote `origin` = `https://github.com/gamer4eg/DragonUI.git`, ветка `main`, тегов нет).

Схема работы:

1. Правки делаем в рабочей папке `Нейрослоп/DragonUI` и проверяем в игре.
2. Проверенную правку копируем в клон `My github/DragonUI` (`DragonUI/`, `DragonUI_Options/`).
3. Коммит + push в нужный билд.

Ветки:

- `test` — тестовый билд. Сюда идут все правки по умолчанию. Версию не меняем.
- `main` — релизный билд. Только по команде «в релиз»: слияние `test → main`,
  версия +1 в последней цифре, тег с этой версией, push.

Пример залива правки в тест:

```bash
cd "/f/С яблока/скрипты/Нейрослоп/My github/DragonUI"
git switch test
git add -A && git commit -m "кратко что поменялось"
git push
```

Правила залива:

- По умолчанию все правки идут в **тестовый билд**.
- В **релизный билд** — только по прямой команде («в релиз»).
- При заливе новой правки в релизный билд версия растёт в последней цифре: `4.0.0 → 4.0.1 → 4.0.2`.
- Версия лежит в двух местах, менять оба:
  - `DragonUI/DragonUI.toc`, строка `## Version:`
  - `DragonUI_Options/DragonUI_Options.toc`, строка `## Version:`
- В релиз не идут `.cloud-attachments/`, `.freebuff/`, `project-id`, временные скрипты.

Текущая версия в файлах: `4.0.0`.

### Окружение git на этом ПК

- Git 2.56, доступ только по **HTTPS** (SSH-ключей нет, `gh` не установлен).
- Логин хранит Git Credential Manager (запись `git:https://github.com` в Диспетчере учётных данных).
- Есть обход блокировок (zapret), он иногда ломает проверку отзыва сертификата:
  `CRYPT_E_REVOCATION_OFFLINE (0x80092013)`.
  Быстрый обход для одной команды: `git -c http.sslBackend=openssl <команда>`.
  Полное лечение — добавить хост отзыва в `C:\zapret-winws\2.00.0\lists\list-exclude-user.txt`
  и перезапустить «start (ALT14).bat».
- Проверка доступа без gh: `git ls-remote https://github.com/gamer4eg/DragonUI.git`.
- Без просьбы пользователя не делать `git push`.

---

## 3. Что уже сделано

### 3.1. Полоса силы артефакта

Файл: `DragonUI/modules/mainbars.lua`, блок `-- ========== ARTIFACT POWER BAR ==========` (~строка 1455).

- Полоса силы артефакта под полосой опыта.
- Видна только на максимальном уровне.
- Тултип в стиле Blizzard, жёлтые подписи (цвета `1.0, 0.82, 0.25`).
- Анимация при повышении уровня артефакта.
- Пульсация, когда есть невложенные очки.

### 3.2. Красная аггро-обводка цели (главная боль)

Файл: `DragonUI/modules/unitframes/target.lua`, блок в `afterInit` (~строки 529–640).

**Проблема.** Родная текстура Blizzard `TargetFrameFlash` постоянно переставляется и
растягивается самим Blizzard (`SetAllPoints` при показе, сброс размера). Поэтому обводка
прыгала, раздувалась и не облегала фрейм.

**Решение.**

- Родную `TargetFrameFlash` больше не стилизуем: держим её с `alpha = 0`
  (функция `ApplyTargetThreatStyle`).
- Своя копия текстуры рисуется на отдельном фрейме-держателе
  `DragonUI_TargetThreatGlowFrame`, уровень `TargetFrame:GetFrameLevel() + 2`
  (выше золотой рамки, которая перекрывала свечение).
- Видимость берём из логики, а не из объекта Blizzard:
  `UnitThreatSituation("player", "target") >= 3`.
- Обновление по событиям: `PLAYER_TARGET_CHANGED`, `UNIT_THREAT_SITUATION_UPDATE`,
  `UNIT_THREAT_LIST_UPDATE`, `PLAYER_REGEN_ENABLED` + повтор через `C_Timer.After(0.1, …)`
  (плашка имени меняет размер через мгновение после смены цели).
- Также вызывается из хуков `TargetFrame_CheckClassification` и
  `UnitFrameThreatIndicator_Update`, и из хуков `Show`/`SetAlpha` самого `TargetFrameFlash`.

**Арт.** Одно кольцо `188×67` в текстуре `512×256`:
`Interface\AddOns\DragonUI\Textures\UnitFrames\Target\ui-hud-unitframe-target-portraiton-incombat-2x.blp`
(BLP2, comp=2, alphaBits=8, alphaType=7 → DXT5).

Арт белый: цвет задаётся `SetVertexColor(1, 0, 0)` (как у Blizzard, которая красит
`TargetFrameFlash` в красный). Без этого свечение было белым.

Геометрия арта (пиксели 512×256): полоса имени `y 22..47`, обводка полос `y 48..113`,
диск портрета `x 239..375`, `y 0..125` (в 2× это ~136×125 px).

Разрезано на две текстуры, чтобы круг не превращался в овал при двухстрочном имени:

| Часть | Что обводит | TexCoord | Размер | Привязка |
|---|---|---|---|---|
| прямая | имя + полосы здоровья/ресурса | `u 0 .. 248/512`, `v 0 .. 113/256` | до краёв | `TOPLEFT` к `TargetFrameNameBackground (0, 1)`, `BOTTOMRIGHT` к `TargetFrameManaBar (-2, -2)` |
| диск | портрет | `u 239/512 .. 375/512`, `v 0 .. 125/256` | 72×72 | `CENTER` к `TargetFramePortrait (0, -1)` |

Прозрачное «окно» диска меньше портрета (56), поэтому портрет закрывает середину свечения,
а красный ореол остаётся снаружи. Смешивание `ADD`, `alpha 0.75`.

По вертикали обе части: `v = 0 .. 134/256`. Режим смешивания `ADD`, `alpha = 0.7`.

**Раскладка цели (для справки, из `target_style.lua`):**

- портрет 56×56, `TOPRIGHT (-47, -15)`
- полоса здоровья 125×20
- полоса маны 132×9.5, `RIGHT` к портрету `LEFT`, `+6.5, -16.5`
- плашка имени 135×14 (одна строка) или 155×26 (две строки), `BOTTOMLEFT` к `HealthBar TOPLEFT (-0.5, 0.2)`, `NAME_BG_WIDTH = 135`

### 3.3. Бейдж процентов агро

Файл: `DragonUI/modules/unitframes/target_style.lua`:

- создание `frameElements.threatNumeric` (~строка 930)
- `LayoutThreatNumeric` внутри этого блока
- forward-local `AnchorThreatNumeric`, вызов из `ApplyNameBackgroundLayout` (~строки 110–140)
- обновление текста и цвета (~строки 635–665): жёлтый, оранжевый, красный

**Проблема.** Бейдж считался как для однострочного имени и наезжал на вторую строку.

**Решение.** Смещение по Y: `-20 + extra`, где `extra = высота плашки − 14`.
Одна строка → `extra = 0`; две строки → `extra = 12`, бейдж поднимается на 12 px.
(Раньше было `-20 - extra` — бейдж уезжал вниз.)

---

## 4. Не проверено в клиенте

- Появилось ли свечение после переноса на слой `+2` и нет ли смещений.
- Правильна ли толщина прямой части (смещения `-2, 2` и `-7.5, -2`).
- Поднялся ли бейдж агро над двухстрочной плашкой имени.

Если свечения нет — проверить `TargetFrame.DragonUI_ThreatGlow` через `/dump`
и поднять уровень держателя до `+3` или до `TargetFrameTextureFrame`.

---

## 5. Полезные факты по 7.3.5

- Доступны: `EnumerateFrames`, `Texture:GetVertexColor`, `C_Timer.After`.
- `TargetFrame.threatIndicator` и `TargetFrame.NumericalThreat` — отдельные объекты Blizzard;
  в `hideListFn` они спрятаны, для новой обводки не используются.
- Сам клиент — `C:\Tauri-legion\ruRU\...`, баг-репорт и тесты только вручную в игре.

---

## 6. Что класть в релиз

- `DragonUI/`, `DragonUI_Options/`
- этот файл (по желанию)
- **не** класть `.cloud-attachments/`, `.freebuff/`, временные скрипты и `*.blp`-дампы из `%TEMP%`
