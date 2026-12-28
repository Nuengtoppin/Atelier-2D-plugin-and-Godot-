@tool
extends RefCounted
const L10n = preload("localization.gd")

# Keep the original controls and signals. Only one secondary row is open.
var ui
var header=HFlowContainer.new()
var panels={}
var tabs={}
var current=""
var fold=Button.new()
var auto_key_xy=CheckBox.new()
var stamp=Label.new()
var active_track=Label.new()
var range_button: Button
var range_dialog=ConfirmationDialog.new()
var range_enabled=CheckBox.new()
var range_in=SpinBox.new()
var range_out=SpinBox.new()
var range_error=Label.new()
var range_target=[]
var range_clip=[]
var range_span=Vector2.ZERO
var track_types=MenuButton.new()
var transport=[]
var exit_button:Button
var previous: Button
var next: Button
var nav
var row_for_channels
var scale=1.0

func icon(b,key,hint):
	b.tooltip_text=hint
	b.accessibility_name=hint
	var base=EditorInterface.get_base_control()
	if base.has_theme_icon(key,"EditorIcons"):
		b.icon=base.get_theme_icon(key,"EditorIcons")
		b.text=""

func tab(id,label,hint,content):
	var b=Button.new()
	b.text=label
	b.tooltip_text=hint
	b.toggle_mode=true
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(toggle.bind(id))
	header.add_child(b)
	tabs[id]=b
	panels[id]=content
	content.hide()

func tool(text,hint,callback):
	var b=Button.new()
	b.text=text
	b.tooltip_text=hint
	b.focus_mode=Control.FOCUS_NONE
	b.pressed.connect(callback)
	header.add_child(b)
	return b

func arrange(panel,management,playback,keys):
	ui=panel
	scale=EditorInterface.get_editor_scale()
	nav=ui.host.workspace.desk.topic.get_parent()
	ui.add_child(header)
	ui.move_child(header,0)
	header.add_theme_constant_override("h_separation",4)
	header.add_theme_constant_override("v_separation",2)
	ui.list.reparent(header)
	tool("☰",L10n.pair("Библиотека клипов","Clip library"),ui.library.open_library)
	ui.list.tooltip_text=L10n.t("Текущий клип")
	tab("clip",L10n.t("Клип"),L10n.t("Создать клип, настроить длительность, FPS и экспорт"),management)
	header.add_child(VSeparator.new())
	var actions={}
	for child in playback.get_children():
		if child is Button:actions[child.text]=child
	previous = tool("−1",L10n.t("Предыдущий кадр"),step.bind(-1))
	for text in ["◀","▶",L10n.t("Пауза"),L10n.t("К основе")]:
		var b=actions[text]
		b.reparent(header)
		transport.append(b)
		b.custom_minimum_size.x=29*scale
		b.focus_mode=Control.FOCUS_NONE
		b.tooltip_text={"◀":L10n.t("Воспроизвести назад"),"▶":L10n.t("Воспроизвести"),L10n.t("Пауза"):L10n.t("Пауза"),L10n.t("К основе"):L10n.t("Остановить и вернуть исходную позу")}[text]
	transport[3].text=L10n.pair("Стоп","Stop")
	transport[3].tooltip_text=L10n.pair("Сбросить пробную позу и оставить клип открытым","Reset the preview pose and keep the clip open")
	exit_button=tool(L10n.pair("Выйти","Exit"),L10n.pair("Закрыть клип и вернуться к рисунку","Close the clip and return to the drawing"),ui.exit_timeline)
	next = tool("+1",L10n.t("Следующий кадр"),step.bind(1))
	tool(L10n.pair("Весь клип","Fit clip"),L10n.pair("Ctrl + колесо: масштаб. Shift + колесо: прокрутка.","Ctrl + wheel to zoom. Shift + wheel to pan."),fit_clip)
	auto_key_xy.text=L10n.pair("Автоключ XY","Auto-key XY")
	auto_key_xy.tooltip_text=L10n.pair("Записывать обе оси XY в текущем кадре при отпускании. Отмена жеста ключей не создаёт.","Key both XY axes at the current frame when the gesture ends. A cancelled gesture leaves no keys.")
	header.add_child(auto_key_xy)
	ui.loop.reparent(header)
	icon(ui.loop,"Loop",L10n.t("Повторять клип"))
	setup_range()
	ui.frame_box.reparent(header)
	ui.frame_box.suffix=""
	ui.frame_box.custom_minimum_size.x=113*scale
	stamp.add_theme_color_override("font_color",Color("a7bdd3"))
	header.add_child(stamp)
	active_track.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	active_track.clip_text=true
	active_track.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	active_track.add_theme_color_override("font_color",Color("a7bdd3"))
	header.add_child(active_track)
	# Keep numeric time and speed available with the clip settings.
	for control in [ui.rate,ui.fps,ui.seconds,ui.export_button]:control.reparent(management)
	ui.timeline.hide()
	playback.hide()
	var xy=ui.row()
	for control in management.get_children():
		if control is Button and control.text in [L10n.t("Поле XY"),L10n.t("Сетка 3×3"),L10n.t("Записать позу")]:control.reparent(xy)
	ui.button(xy,L10n.pair("Диапазоны XY…","XY ranges…"),ui.edit_axes)
	row_for_channels=ui.row()
	ui.channels.reparent(row_for_channels)
	panels.channel=row_for_channels
	tabs.channel=track_types
	row_for_channels.hide()
	track_types.text=L10n.pair("Дорожки…","Tracks…")
	track_types.tooltip_text=L10n.pair("Выберите тип дорожки для ключа в текущем кадре.","Choose a track type to key at the current frame.")
	track_types.focus_mode=Control.FOCUS_NONE
	header.add_child(track_types)
	var choices=track_types.get_popup()
	var names=ui.channels.Types.NAMES
	for kind in names:
		var caption=names[kind]
		if kind=="x":caption=L10n.pair("Позиция X","Position X")
		if kind=="y":caption=L10n.pair("Позиция Y","Position Y")
		choices.add_item(caption)
	choices.add_separator()
	var ripple_index=choices.item_count
	var ripple_id=names.size()+1
	var hide_id=names.size()+2
	choices.add_item(L10n.pair("Сдвиг хвоста…","Ripple keys…"),ripple_id)
	choices.add_item(L10n.pair("Скрыть правку дорожки","Hide track controls"),hide_id)
	track_types.about_to_popup.connect(func():
		choices.set_item_disabled(ripple_index,ui.lane.key_selection.is_empty() or ui.protect_clock())
		choices.set_item_disabled(choices.item_count-1,current!="channel"))
	choices.id_pressed.connect(func(index):
		if index==ripple_id:
			ui.channels.open_ripple()
			return
		if index==hide_id:
			if current=="channel":toggle("channel")
			return
		ui.channels.select_kind(index)
		if current!="channel":toggle("channel"))
	tab("key",L10n.t("Ключ"),L10n.t("Ключ параметра, ручная форма и Warp"),keys)
	tab("xy","XY",L10n.t("Поле поз и запись позы"),xy)
	header.add_child(VSeparator.new())
	actions[L10n.t("В игру…")].reparent(header)
	fold.text=L10n.t("Свернуть")
	fold.toggle_mode=true
	fold.toggled.connect(func(on):
		ui.lane.visible=not on
		if on:current=""
		fold.text=L10n.pair("Развернуть", "Expand") if on else L10n.t("Свернуть")
		apply_layout())
	header.add_child(fold)
	# Rows and status precede the sheet so the selected controls are reachable
	# even when Godot gives the bottom dock very little height.
	ui.move_child(ui.lane,ui.get_child_count()-1)
	ui.lane.size_flags_vertical=Control.SIZE_EXPAND_FILL
	ui.status.hide()
	ui.status.minimum_size_changed.connect(sync_hint)
	# Flow can wrap after the native dock receives its final width.
	header.resized.connect(reserve,CONNECT_DEFERRED)
	ui.resized.connect(reserve,CONNECT_DEFERRED)
	ui.add_theme_constant_override("separation",3)

func setup_range():
	range_button=tool("A–B",L10n.pair("Диапазон предпросмотра","Preview range"),open_range)
	range_button.toggle_mode=true
	range_dialog.title=L10n.pair("Диапазон предпросмотра A–B","Preview range A–B")
	range_dialog.dialog_hide_on_ok=false
	ui.add_child(range_dialog)
	var content=VBoxContainer.new()
	range_dialog.add_child(content)
	range_enabled.text=L10n.pair("Воспроизводить только диапазон","Play only the range")
	content.add_child(range_enabled)
	var bounds=HBoxContainer.new()
	content.add_child(bounds)
	ui.spin(bounds,range_in,L10n.pair("Начало, с","Start, s"),0,1,0.001,0)
	ui.spin(bounds,range_out,L10n.pair("Конец, с","End, s"),0,1,0.001,1)
	var hint=Label.new()
	hint.text=L10n.pair("Повтор A–B включается кнопкой повтора на Timeline.","The Timeline loop button repeats the A–B range.")
	content.add_child(hint)
	content.add_child(range_error)
	range_dialog.confirmed.connect(apply_range)
	range_dialog.canceled.connect(update_readout)
	range_enabled.toggled.connect(func(on):
		range_in.editable=on
		range_out.editable=on)

func active_range() -> Vector2:
	if not is_instance_valid(ui.figure) or ui.selected=="" or range_clip!=[ui.figure.get_instance_id(),ui.selected]:
		return Vector2.ZERO
	var result=Vector2(range_span.x,minf(range_span.y,ui.timeline.max_value))
	return result if result.y>result.x else Vector2.ZERO

func open_range():
	if ui.selected=="" or not is_instance_valid(ui.figure):return
	ui.pause()
	var current_range=active_range()
	range_in.max_value=ui.timeline.max_value
	range_out.max_value=ui.timeline.max_value
	range_in.value=current_range.x
	range_out.value=current_range.y if current_range.y>0 else ui.timeline.max_value
	range_enabled.button_pressed=current_range.y>0
	range_in.editable=range_enabled.button_pressed
	range_out.editable=range_enabled.button_pressed
	range_error.text=""
	range_target=[ui.figure.get_instance_id(),ui.selected]
	update_readout()
	range_dialog.popup_centered()

func apply_range():
	if not is_instance_valid(ui.figure) or range_target!=[ui.figure.get_instance_id(),ui.selected]:
		range_dialog.hide()
		update_readout()
		return
	if range_enabled.button_pressed and range_out.value<=range_in.value:
		range_error.text=L10n.pair("Конец должен быть позже начала.","End must be after start.")
		return
	range_clip=range_target.duplicate()
	range_span=Vector2(range_in.value,range_out.value) if range_enabled.button_pressed else Vector2.ZERO
	range_dialog.hide()
	ui.update_sheet()

func fit_clip():
	ui.lane.time_zoom=1.0
	ui.lane.time_start=0.0
	ui.lane.queue_redraw()

func step(direction):
	if ui.selected=="":return
	var fps=ui.cel_clip().get("fps",ui.fps.value)
	var frame=roundi(ui.seconds.value*fps)+direction
	ui.pause()
	ui.seek(clampf(frame/fps,0,(ui.cel_clip().frames-1)/fps if ui.cel_clip() else ui.timeline.max_value))

func toggle(id):
	current="" if current==id else id
	if fold.button_pressed:fold.button_pressed=false
	apply_layout()

func sync_hint():
	if not is_instance_valid(ui.status):return
	header.tooltip_text=ui.status.text

func update_readout():
	if ui.selected=="":
		stamp.text=L10n.t("Нет клипа")
	else:
		var clip=ui.cel_clip()
		stamp.text=("/ %d    ·    %.0f fps"%[clip.frames,clip.fps]) if clip else L10n.t("%.2f с")%ui.seconds.value
	stamp.tooltip_text=ui.status.text
	var idx=ui.lane.selected
	var caption=""
	if idx>=0 and idx<ui.lane.rows.size():
		var track=ui.lane.rows[idx]
		caption=str(track.label)+"  ·  "+str(track.get("value","—"))
	active_track.text=caption
	active_track.tooltip_text=L10n.pair("Выбранная дорожка", "Selected track")+": "+caption
	for b in transport:b.disabled=ui.selected==""
	var span=active_range()
	range_button.disabled=ui.selected==""
	range_button.set_pressed_no_signal(span.y>0)
	range_button.tooltip_text=L10n.pair("Диапазон предпросмотра","Preview range")+(" %.3f–%.3f s"%[span.x,span.y] if span.y>0 else "")
	auto_key_xy.disabled=ui.selected==""
	if auto_key_xy.disabled:auto_key_xy.set_pressed_no_signal(false)

func sync():
	if not ui.is_visible_in_tree():return
	if ui.selected=="":current="clip"
	tabs.channel.disabled=ui.selected==""
	tabs.key.disabled=ui.entries.is_empty() or ui.selected==""
	tabs.xy.disabled=tabs.key.disabled
	if current!="" and tabs[current].disabled:current=""
	apply_layout()

func on_visibility():
	if not is_instance_valid(nav):return
	nav.visible = not ui.is_visible_in_tree() and not ui.host.edit_screen.active
	var scroll=ui.host.workspace.bottom_view
	scroll.follow_focus=not ui.is_visible_in_tree()
	scroll.scroll_horizontal=0
	scroll.scroll_vertical=0
	if ui.is_visible_in_tree():
		apply_layout()
	else:
		auto_key_xy.set_pressed_no_signal(false)
		ui.host.workspace.bottom_view.custom_minimum_size.y=100*scale

func apply_layout():
	for id in panels:
		panels[id].visible=current==id
		if id!="channel":tabs[id].set_pressed_no_signal(current==id)
	ui.status.visible=current!=""
	update_readout()
	if not ui.is_visible_in_tree():return
	reserve()

func reserve():
	if not is_instance_valid(ui) or not ui.is_visible_in_tree():return
	var view=ui.host.workspace.bottom_view
	var wanted=minf(reserved_height()+6*scale,ui.get_viewport_rect().size.y*0.32)
	if not is_equal_approx(view.custom_minimum_size.y,wanted):view.custom_minimum_size.y=wanted

# Reserve only the controls actually visible, not a 250/316 px slab.
# The native split keeps its own drag height; this is just a minimum.
func reserved_height():
	var h=header.get_combined_minimum_size().y+8*scale
	if not fold.button_pressed:h+=ui.lane.get_combined_minimum_size().y+3*scale
	if current!="":
		h+=panels[current].get_combined_minimum_size().y+3*scale
		h+=ui.status.get_combined_minimum_size().y+3*scale
	return h
