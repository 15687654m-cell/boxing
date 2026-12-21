# Источники движений рук

Игра содержит [архив исходных файлов](../docs/ArmSources.zip) и [библиотеку Godot](../assets/BoxingArms.res). В архиве сохранены 26 исходных клипов без правок, их контрольные суммы SHA-256 и сведения об авторстве. Для игры достаточно библиотеки, подключение к интернету не требуется.

## ACCAD / The Ohio State University

Open Motion Project by ACCAD/The Ohio State University is licensed under a [Creative Commons Attribution 3.0 Unported License](https://creativecommons.org/licenses/by/3.0/).

Из [коллекции университета](https://accad.osu.edu/research/motion-lab/mocap-system-and-data) взяты 20 файлов BVH из [Male 2](https://accad.osu.edu/sites/accad.osu.edu/files/Male2_bvh.zip). Они содержат движения для джебов, кроссов, боковых, апперкотов, ударов по корпусу, блоков, уклонов и перемещения в стойке.

SHA-256 архива Male2_bvh.zip  
`f30dc56f8557d4b9f1bd6b8b0c4218c076471de0a9c1a20f3bc4a8b776cc14b1`

## Quaternius / KinemIQ

Из [KinemIQ Free Game Animations v1.0](https://github.com/Kinemiq/free-game-animations/releases/tag/v1.0) взяты шесть файлов GLB. Автор движений Universal Animation Library — [Quaternius](https://quaternius.com/). KinemIQ перенесли движения на общий скелет, обработали и экспортировали клипы. Условия использования указаны в [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

В архив входят левый джеб, правый прямой, реакции на удары в голову и корпус, падение назад и подъём с пола. [Копия набора GLB](https://huggingface.co/datasets/Kinemiq/free-game-animations/resolve/main/KinemIQ_Free_Animations_CC0_GLB.zip) совпадает по SHA-256 с релизом GitHub.

SHA-256 архива KinemIQ_Free_Animations_CC0_GLB.zip  
`64ca5ab4a92c9da079c5e88ca509391b0a58a24ccf2a1307b16e2f0fc6b23ffc`

## Перенос в игру

Для каждого исходного кадра по иерархии костей рассчитаны положения плеча, локтя и запястья. Библиотека хранит четыре нормализованных направления в системе координат игры с исходной частотой 30 кадров в секунду. Всего перенесено 1 933 кадра. Большинство ударов бойцы выполняют из левосторонней стойки, поэтому некоторые зеркальные варианты остаются в библиотеке как запасные.

В игре `recorded_arms.gd` подбирает фрагмент, совмещает кадр удара с таймером боя и плавно смешивает соседние записи. Длины сегментов берутся отдельно для каждого скелета. Точки контакта парных движений, ограничения локтей, опора на канат и пол рассчитываются игровыми скриптами. Для опоры используются отдельные фрагменты стойки и ограничения контакта. Отдельной исходной записи боя у канатов в этих двух наборах нет.

## Проверка происхождения

Из корня проекта можно запустить проверку в Godot 4.8.

```sh
godot --headless --fixed-fps 60 --script res://check_recordings.gd
```

Для независимого сравнения каждого ключа с BVH или GLB нужны Python 3, NumPy, SciPy и Godot. Если движка нет в PATH, передай путь к нему вторым аргументом команды.

```sh
python docs/verify_sources.py
```

Скрипт заново вычисляет направления из оригиналов и сравнивает с 7 732 ключами Godot, включая направление, сторону и номер кадра. Эта проверка не изменяет ресурсы проекта.
