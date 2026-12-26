extends Node2D

func _ready():
	for button in $Actions.get_children():
		button.pressed.connect($Actor.play_action.bind(button.name.to_lower()))

func _unhandled_key_input(event):
	if event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3]:
		$Actions.get_child(event.keycode - KEY_1).pressed.emit()
