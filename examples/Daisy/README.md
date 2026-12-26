# Daisy · Ромашка

Откройте `Playground.tscn` и нажмите F6. Кнопки и клавиши 1, 2, 3 запускают кивок, улыбку и раскрытие лепестков. Их можно сочетать. Для F5 в копии проекта выберите Playground основной сценой.

## Как менять рисунок и движение

1. Откройте `Studio.tscn` в Edit. Исходный рисунок находится в `samples/daisy.svg`. Корень сцены уже является Figure, это нужно для сборки игрового объекта.
2. Выберите `Face` и `Crown` вместе. В режиме привязки обе группы связаны с `Bone_2`. В «Позе» задайте 18° и проверьте, что центр лица следует за концом кости. Сбросьте пробную позу.
3. В «Весах» выберите `Stalk`. Стебель, лист и жилка используют общую сетку с двумя костями. Кисть первой кости у сустава меняет изгиб. Для этих трёх деталей достаточно сетки.
4. У `Face/Mouth` откройте ключи формы Smile. Средний узел при 100% опускается на 11 единиц. У `Crown` инструмент Warp показывает общую плавную сетку 3×3. Край разблокирован для расширения лепестков, середина остаётся на месте.
5. В клипе Daisy проверьте кадры 1, 13 и 24. Дорожки поворота второй кости, Smile и Warp назначены в «Для игры» действиям `nod`, `smile`, `bloom`. Процент действия задаёт положение во времени. Максимум движения приходится на кадр 13 (около 52%), при 100% цветок снова в покое.
6. Сохраните Studio. `Actor.tscn` ссылается на неё, поэтому для правок рисунка не требуется заново собирать Actor. Для отдельной сборки выберите новое имя файла.

## Проверка правки на двух экземплярах

1. В отдельной копии проекта откройте `examples/Daisy/Pair.tscn` и нажмите F6. Для F5 назначьте эту сцену основной в копии. Левая ромашка улыбается каждые две секунды, правая неподвижна.
2. Остановите игру. Откройте `Studio.tscn` в Edit. Выберите `daisy/Daisy/Face/Mouth`, затем существующий ключ формы **Smile** на 100%. Перетащите средний узел ещё на пять единиц вниз. Верните ползунок к нулю, выйдите из режима правки ключей и сохраните Studio под тем же именем (Ctrl+S).
3. Закройте Studio и откройте снова. На 100% проверьте новую форму, затем вернитесь к нулю. Снова запустите Pair. На первой секунде смещение среднего узла слева должно составлять 16 единиц вместо 11. Правая ромашка остаётся в исходной позе.
4. В `AnimationPlayer` сцены Pair проверьте дорожку `Left:game/smile/value`. У неё три значения — 0, 52.173913 и 0. Среднее значение соответствует кадру 13 клипа Daisy, когда ключ формы Smile достигает 100%.

При сохранении формы оставьте путь к Studio и публичное имя `smile` прежними. Actor хранит ссылку на Studio. Для такой правки достаточно сохранить сцену и заново запустить игру. Повторная сборка Actor и переназначение дорожки не нужны. Это проверка нового запуска, обновление уже запущенной игры не проверялось.

## Playback and checks

Run `Playground.tscn` with F6. Press 1 to nod, 2 to smile and 3 to bloom. The buttons call the same Actor API as `$Actor.play_action("smile")`. Each action returns to rest. To hold the peak, use `$Actor.set_parameter("smile", 1200.0 / 23.0)`, then `$Actor.release_parameter("smile")`.

From the repository root, run `./tools/CheckDaisy.ps1 -Godot <path-to-Godot-console>`. The script creates a temporary project and prints its path. It starts with an empty root Figure and Skeleton2D, imports the SVG through the editor library, drives editor controls and canvas events, saves and reopens Studio, builds Actor and runs the example as the main scene. The fixed-rate runtime check measures the 65-frame motion at 60 fps. The scratch project retains the generated files and logs.

For a side-by-side comparison run `Pair.tscn`. The two instances share a linked Studio. Only the left instance has an AnimationPlayer track. The script also edits the existing Smile key in Edit, saves Studio at its original path without a thumbnail, reopens it and replays the same track in a new process. It verifies both instances at five times and compares the Actor and Pair file hashes before and after the edit.
