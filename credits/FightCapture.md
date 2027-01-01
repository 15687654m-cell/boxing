# Движения свободного боя

Нажми **Пробел** в обычном матче. Если в игре есть полный ресурс `assets/fight_capture.res`, обе модели переходят на новый контроллер. Он работает с 26 дорожками. В исходниках GitHub файла нет. Без пакета игра использует резервную анимацию с теми же правилами захвата. Пакет с пропущенными дорожками отклоняется целиком.

В обычном обмене ударами Рапи использует 16 анимаций Mixamo. Рокки использует восемь анимаций AFK. Для клинча служат две синхронные записи CMU. Движение по рингу, опора на настил, ограничения суставов, взгляд, контакт с канатами и отдача от ударов рассчитываются в игре. Когда установлен пакет, заготовленные серии у канатов отключены. Нокдауны, перерывы, празднования и отдельные демонстрации по клавишам D и T сохранили свои анимации.

## Клинч и защита

В свободном бою Рокки сам сокращает дистанцию после обмена ударами. Он может перехватить руки Рапи, когда обе стороны закончили комбинации и у него есть место для опоры на хвост. За один захват разрешена одна атака двумя задними лапами. Захват сам по себе очков не даёт. Урон и блок определяет общая проверка контакта. Если места или сил для удара не хватило, бойцы расходятся. При обычном клинче сохраняется вариант без удара.

При прямых ударах Рапи прикрывает щёку второй перчаткой. Момент контакта соответствует кадру в исходной записи. Скорость замаха и возврата задаётся в `src/animation/capture/ring_clips.gd`. Проверить захват, удар, паузу и выход из клинча можно с пакетом и без него командой `godot --headless --path . --script res://tests/check_live_combat.gd`.

## Новая работа ног

В режиме кикбоксинга `src/animation/capture/ring_clips.gd` синхронизирует ноги с защитой из High Center Block и Boxing Idle. Круговой удар прерывается после разгибания и возвращается через согнутое колено. Опорная стопа остаётся на месте и разворачивается вместе с бедром. Проверка попадания выполняется по движению голени и стопы. Клавиша **L** запрещает Рапи выбирать новые удары ногами, повторное нажатие их разрешает.

Рокки выбирает Hop или Hop_Fast по скорости при отрыве и заканчивает прыжок обеими лапами. Отдельные фрагменты Box и Box_Combo отвечают за короткий выпад и взмах с каждой стороны. Во время Tail_Kick опора хвоста предшествует подъёму обеих задних лап. Пакеты предыдущей версии с 25 дорожками продолжают работать, для них используется обычный Hop.

## Подготовка пакета

Создай за пределами проекта каталог `captures` с папками `human` и `clinch`. Сохрани в `human` файлы из [Mixamo](https://www.mixamo.com/). В таблице приведены описания карточек. Используй стандартный скелет Mixamo, FBX Binary, Without Skin, 60 FPS, Keyframe Reduction None и исходную длину клипа. Указатели фаз в `src/animation/capture/fight_takes.gd` относятся к этим настройкам.

| Имя файла | Описание в каталоге |
| --- | --- |
| Idle.fbx | Boxing Idle |
| Advance.fbx | Medium Boxing Step Forward |
| Retreat.fbx | Medium Boxing Step Backward |
| SideStepLeft.fbx | Short Left Boxing Side Step |
| JabLeft.fbx | Boxing Leading Hand Jab |
| CrossRight.fbx | Back Hand Cross |
| HookLeft.fbx | Boxing Lead Hand Hook |
| UppercutRight.fbx | Boxing Back Hand Uppercut |
| Body.fbx | Boxing Body Jab Cross Short |
| FrontKick.fbx | Male Thrust Kick With The Lead Foot |
| Roundhouse.fbx | Mma Roundhouse Kick |
| Block.fbx | High Center Block |
| Slip.fbx | Boxing Dodge Retreat |
| Duck.fbx | Boxing Dodge Advance |
| HeadHit.fbx | Receiving A Medium Hit To The Head From A Left Punch |
| BodyHit.fbx | Receiving A Hit In The Stomach |

У Рокки использованы Idle, Hop, Hop_Fast, Box, Box_Combo, Lean_Back, Hit и Tail_Kick из [AFK Kangaroo](https://afk.ai/auto-rig/kangaroo). Помести [kangaroo.glb](https://afk.ai/auto-rig-models/kangaroo.glb) в `captures`. Переносится только движение. Модель Рокки остаётся прежней.

Сохрани в `clinch` записи [18_05.bvh](https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/09a07f54f3bbb58797325f009282d0b2048a2871/data/018/18_05.bvh) и [19_05.bvh](https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/09a07f54f3bbb58797325f009282d0b2048a2871/data/019/19_05.bvh). Два актёра исполняют захват за руку с сопротивлением. Для клинча игра использует часть общей записи, меняет разворот плеч и удерживает перчатки у плеча и предплечья соперника. Это адаптация захвата.

The data used in this project was obtained from mocap.cs.cmu.edu.
The database was created with funding from NSF EIA-0196217.
[CMU and BVH conversion credits](CMU.md)

## Сборка и проверка

Запускай из корня проекта в Blender 4.3 и Godot 4.8. В примере папка с исходными записями находится рядом с проектом.

```sh
blender -b --factory-startup --python-exit-code 1 --python scripts/sample_fight.py -- ../captures ../captures/fight.json
godot --headless --path . --script res://scripts/build_fight.gd -- "$PWD/../captures/fight.json"
godot --headless --path . --script res://tests/check_capture.gd
```

Первый шаг приводит ориентацию суставов к осям бойца и частоте 60 Гц. Второй собирает сжатый игровой ресурс. Последний запускает 40 секунд матча, принудительно вызывает захват на 17,5 секунде и проверяет паузу, опору хвоста, попадания обеих сторон и координаты скелетов. Успешный прогон заканчивается строкой `FIGHT_PLAYBACK_OK`.

При экспорте включи `assets/fight_capture.res` и `assets/rapi/rapi_body.bin`. Храни исходные FBX, BVH и промежуточный JSON вне Git. Условия использования Mixamo описаны в [справке Adobe](https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html).
