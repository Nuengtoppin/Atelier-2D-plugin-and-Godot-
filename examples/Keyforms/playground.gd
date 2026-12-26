extends Node2D

func _ready():
	for id in ["blink","pupil","turn","gaze_x","gaze_y","head_x"]:
		var caption = Label.new()
		var slider = HSlider.new()
		slider.name = id
		var action = $Actor.controls()[id]
		slider.min_value = action.lo
		slider.max_value = action.hi
		slider.step = (action.hi-action.lo)/100.0
		slider.value = 0 if id in ["blink","pupil","turn"] else 50
		$Controls.add_child(caption)
		$Controls.add_child(slider)
		var title = "321   /   RightPupil" if id == "pupil" else id.capitalize()
		var update = func(v):
			$Actor.set_parameter(id, v)
			caption.text = title + "     " + String.num(v,2)
		slider.value_changed.connect(update)
		update.call(slider.value)
	var reset = Button.new()
	reset.text = "Reset"
	reset.pressed.connect(func():
		for child in $Controls.get_children():
			if child is HSlider: child.value = 0 if child.name in [&"blink",&"pupil",&"turn"] else 50)
	$Controls.add_child(reset)
