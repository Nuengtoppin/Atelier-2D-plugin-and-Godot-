# Daisy · Ромашка

Откройте `Playground.tscn` и нажмите F6. Кнопки и клавиши 1, 2, 3 запускают кивок, улыбку и раскрытие лепестков. Их можно сочетать. Для F5 в копии проекта выберите Playground основной сценой.

## Как менять рисунок и движение

1. Откройте `Studio.tscn` в Edit. Исходный рисунок находится в `samples/daisy.svg`. Корень сцены уже является Figure, это нужно для сборки игрового объекта.
2. Выберите `Face` и `Crown` вместе. В режиме привязки обе группы связаны с `Bone_2`. В «Позе» задайте 18° и проверьте, что центр лица следует за концом кости. Сбросьте пробную позу.
3. В «Весах» выберите `Stalk`. Стебель, лист и жилка используют общую сетку с двумя костями. Кисть первой кости у сустава меняет изгиб. Для этих трёх деталей достаточно сетки.
4. У `Face/Mouth` откройте ключи формы Smile. Средний узел при 100% опускается на 11 единиц. У `Crown` инструмент Warp показывает общую плавную сетку 3×3. Край разблокирован для расширения лепестков, середина остаётся на месте.
5. В клипе Daisy проверьте кадры 1, 13 и 24. Дорожки поворота второй кости, Smile и Warp назначены в «Для игры» действиям `nod`, `smile`, `bloom`. Процент действия задаёт положение во времени. Максимум движения приходится на кадр 13 (около 52%), при 100% цветок снова в покое.
6. Сохраните Studio. `Actor.tscn` ссылается на неё, поэтому для правок рисунка не требуется заново собирать Actor. Для отдельной сборки выберите новое имя файла.

## Playback and checks

Run `Playground.tscn` with F6. Press 1 to nod, 2 to smile and 3 to bloom. The buttons call the same Actor API as `$Actor.play_action("smile")`. Each action returns to rest. To hold the peak, use `$Actor.set_parameter("smile", 1200.0 / 23.0)`, then `$Actor.release_parameter("smile")`.

From the repository root, run `./tools/CheckDaisy.ps1 -Godot <path-to-Godot-console>`. The script creates a temporary project and prints its path. It starts with an empty root Figure and Skeleton2D, imports the SVG through the editor library, drives editor controls and canvas events, saves and reopens Studio, builds Actor and runs the example as the main scene. The fixed-rate runtime check measures the 65-frame motion at 60 fps. The scratch project retains the generated files and logs.
