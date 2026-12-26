# Из Figure в игровую сцену

Откройте `examples/Runtime/Pair.tscn` и нажмите F6. Слева AnimationTree
проигрывает дорожку AnimationPlayer, справа второй экземпляр того же
`DialActor.tscn` удерживает значение 35. Оба ссылаются на `Dial.tscn`.
У стрелки и SharedParameter одна шкала времени и одно публичное имя `level`.

## Подготовка в Atelier

1. Сохраните Figure отдельной сценой с Figure в корне и дочерним AtelierMotion.
   Запишите ключи общего параметра на шкале времени. Для примера Dial это
   значения от −100 до 100 за секунду, одновременно стрелка проходит от −65° до 65°.
2. В панели действий для игры задайте идентификатор `level`, диапазон
   значений и участок клипа. Отметьте дорожки параметра и поворота, сохраните
   действие. Одна дорожка может принадлежать только одному действию.
3. Создайте сцену Actor из панели и выберите новое имя .tscn. Перетащите её
   из FileSystem в свою сцену столько раз, сколько нужно. Для переноса
   в другую игру сохраните пути к Figure, Actor, их ресурсам и
   `res://addons/atelier/runtime/`. Включать плагин в игре не требуется.

Идентификатор действия служит публичным именем. При изменении рисунка
сохраняйте его и имя клипа. Переименование идентификатора требует обновить
дорожки игры и скрипты. Не меняйте служебный путь `Figure/AtelierMotion` в Actor.

## Управление экземпляром

В Inspector у Actor задайте Game → Level → Value и включите Hold, чтобы
применить значение при запуске. Play On Start запускает действие один раз
и имеет приоритет над Hold. Изменения во время игры не переписывают эти настройки.

В AnimationPlayer добавьте дорожку свойства `Left:game/level/value`
относительно корня Pair. Её можно воспроизводить через AnimationTree.
Запись значения сразу удерживает курсор. Для однократного действия используйте
дорожку вызова метода на Actor с `play_action("level", 1.0, false)`.
Остановите дорожку значения перед запуском действия или отпусканием параметра,
иначе следующий ключ снова задаст курсор.

```gdscript
func _ready():
    var dial = $Right
    print(dial.controls().keys())
    if dial.set_parameter("level", 60.0):
        print(dial.get_parameter("level"))
        dial.release_parameter("level")
    dial.action_finished.connect(func(id): print(id))
    dial.play_action("level", -1.0, false)
```

После отпускания снова действует базовая анимация. `get_parameter` вернёт
`null`, а числовое свойство дорожки вернёт стартовое значение или минимум.
Проверьте `last_error`, если не удаётся привязать действие.

## Проверка без окна

```powershell
godot --headless --import
godot --headless --quit-after 60 res://examples/Runtime/Pair.tscn
godot --headless --script res://tests/godot/actor_tracks_check.gd
godot --headless --script res://tests/godot/game_runtime_check.gd
```
