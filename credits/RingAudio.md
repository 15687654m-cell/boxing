# Звуки ринга

В `scenes/audio/RingAudio.scn` хранится 46 фрагментов в формате PCM 16 бит, моно, 24 кГц. Звуки встроены в проект и работают без подключения к сети. Исходные записи голосов и попаданий из прежней сборки перечислены в [описании игры](../README.md).

## Фон зала

[room-tone 44x22x6m gym 02 130626_04.wav](https://freesound.org/people/klankbeeld/sounds/249793/) — klankbeeld, Freesound, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Фрагмент с 1-й по 22-ю секунду сведён в моно, отфильтрован и нормализован. Для циклического воспроизведения начало и конец соединены секундным кроссфейдом. Длительность петли `hall` составляет 20 секунд.

## Записи Freesound

Следующие записи распространяются по [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). В таблице приведены моменты исходных звуков в секундах. Использованы доступные аудиопревью Freesound. Вырезаны отдельные фрагменты, убраны паузы и низкочастотный шум, выровнены уровни и сглажены края.

| Запись и автор | Ресурсы | Моменты |
| --- | --- | --- |
| [Boxing bell, various rings, Soulpepper Toronto](https://freesound.org/people/TRP/sounds/571096/) · TRP | `gong0–1` | 1,69 и 29,19 |
| [Rope under tension](https://freesound.org/people/gear_clinkz/sounds/547862/) · gear_clinkz | `strain0–3` | 2,70 · 4,12 · 4,77 · 7,06 |
| [Rope leathery creaking](https://freesound.org/people/vestibule-door/sounds/664929/) · vestibule-door | `creak0–2` | 2,33 · 2,88 · 4,04 |
| [Sitting Down / Standing Up](https://freesound.org/people/Sheyvan/sounds/476889/) · Sheyvan | `sit0–1` | 1,09 и 6,56 |
| [Wooden Chair, Stand Up](https://freesound.org/people/Kinoton/sounds/656033/) · Kinoton | `rise0–1` | 0,90 и 3,14 |
| [Clothes movements](https://freesound.org/people/xkeril/sounds/788342/) · xkeril | `weave0–2` | 0,85 · 1,36 · 1,92 |
| [Multi-Cloth Interactions Mix 04-07](https://freesound.org/people/Rvgerxini/sounds/682990/) · Rvgerxini | `hold0–2` | 4,51 · 8,93 · 10,88 |

## Библиотеки эффектов

Файлы из [Open Game SFX Index](https://github.com/Mcamento8/open-game-sfx-index/tree/34bbe8b525b5ceff3804915ea745532af11f6055) сверены с хешами Git в этой ревизии. Исходные наборы опубликованы по [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Изменены частота дискретизации, громкость и границы фрагментов.

| Автор и набор | Исходные файлы | Ресурсы |
| --- | --- | --- |
| Kenney · [Impact Sounds](https://kenney.nl/assets/impact-sounds) | `impactPunch_heavy`, `impactPunch_medium`, `impactSoft_heavy`, `impactSoft_medium`, `footstep_carpet`, варианты 000–002 | `bodyBass`, `snap`, `mat`, `pad`, `canvas` |
| Kenney · [RPG Audio](https://kenney.nl/assets/rpg-audio) | `cloth1–3.ogg` | `shift0–2` |
| Kenney · [Interface Sounds](https://kenney.nl/assets/interface-sounds) | `select_001`, `select_002`, `back_001`, `confirmation_001`, `toggle_001` | `ui0–1`, `back`, `confirm`, `toggle` |
| Ogrebane · [Battle Sound Effects](https://opengameart.org/content/battle-sound-effects) | `swish_2–4.wav` | `pass0–2` |
