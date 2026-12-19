# CMU Graphics Lab Motion Capture Database

The data used in this project was obtained from mocap.cs.cmu.edu.
The database was created with funding from NSF EIA-0196217.

[Original database and usage terms](https://mocap.cs.cmu.edu/) · [BVH conversion by Bruce Hahne, hosted on GitHub by una-dinosauria](https://github.com/una-dinosauria/cmu-mocap/tree/09a07f54f3bbb58797325f009282d0b2048a2871)

Исходные записи получены через GitHub. База CMU разрешает включать данные в продукты. Перепродавать записи отдельно, включая конвертированные файлы, нельзя. В составе игры используются отфильтрованные фрагменты. Исходные BVH не распространяются с проектом.

| Запись | Выбранные кадры BVH, отсчёт от нуля | Применение |
| --- | --- | --- |
| [144_13](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/144/144_13.bvh) | 156–1328 | Джеб и работа передней рукой |
| [144_21](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/144/144_21.bvh) | 149–1319 | Удар дальней рукой на разных уровнях |
| [143_23](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/143/143_23.bvh) | 11–787 | Чередование рук в сериях и бой с тенью |
| [79_08](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/079/79_08.bvh) | 96–388 | Повороты и траектория руки в коротких ударах |
| [80_10](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/080/80_10.bvh) | 91–735 | Повторные удары и бой с тенью |

Положение суставов восстановлено из углов и иерархии BVH при частоте около 120 Гц. После сглаживания выбраны отсчёты с частотой 60 Гц. Запись хранит локальные направления двух плеч, предплечий, наклон корпуса и шеи, ось плечевого пояса и небольшое смещение таза. События попадания, положение ног и точка опоры задаются игровым движком.
