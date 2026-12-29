# Локальные анимации Mixamo для боя

[Каталог Boxing](https://www.mixamo.com/#/?limit=96&page=1&query=boxing) содержит несколько клипов с одинаковыми заголовками. При выборе сверяй описание. Используй одного и того же персонажа для всех движений. Сохрани загруженные FBX отдельно от папки проекта. Скрипт читает только анимированный скелет. Исходные FBX и данные движения в репозиторий не входят.

| Движение | Имя файла для конвертации |
| --- | --- |
| Boxing Idle | Idle.fbx |
| Boxing Leading Hand Jab | JabLeft.fbx |
| Back Hand Cross | CrossRight.fbx |
| Boxing Lead Hand Hook, Boxing Back Hand Hook | HookLeft.fbx, HookRight.fbx |
| Boxing Lead Hand Uppercut, Boxing Back Hand Uppercut | UppercutLeft.fbx, UppercutRight.fbx |
| Mid Hook Punch To The Body | BodyHookLeft.fbx или BodyHookRight.fbx |
| High Left Block, High Right Block | BlockLeft.fbx, BlockRight.fbx |
| Уклон влево, вправо | DodgeLeft.fbx, DodgeRight.fbx |
| Head Hit, Stomach Hit | HeadHit.fbx, StomachHit.fbx |
| Short Step Forward, Step Backward | Advance.fbx, Retreat.fbx |
| Short Left Side Step, Short Right Side Step | SideStepLeft.fbx, SideStepRight.fbx |

1. Выбери папку FBX для конвертации. Укажи в имени файла фактическую сторону удара. Если второй стороны нет, игра зеркально отражает движение.
2. Запусти из корня проекта в Blender 4.3 или новее. Замени пути на свои.

```sh
blender --background --factory-startup --python-exit-code 1 --python scripts/sample_mixamo.py -- "/path/to/FBX" "/path/to/mixamo_boxing.json"
```

3. В редакторе Godot открой папку пользовательских данных проекта через меню **Проект**. Помести туда `mixamo_boxing.json` и перезапусти игру. Клавиша **N** управляет использованием записей.
4. Для проверки включи **T**. Камера **3** показывает шаги, **S** замедляет бой. Удали локальный JSON и перезапусти проект, чтобы вернуться к штатным записям.

Для обеих моделей конвертер снимает направления рук, ног, головы и корпуса с частотой 60 Гц. Игровая система сохраняет длины костей, опору стоп, попадания и дистанцию. Удары в серии синхронизируются по отдельным контактам. Специальные движения Рокки, клинч, нокдаун и отдых используют игровые траектории. Если подходящей записи нет, сохраняется прежний приём.
