@tool
extends RefCounted
const L10n = preload("localization.gd")

# Keep the original controls and signals. Only one secondary row is open.
var ui
var header=HBoxContainer.new()
var panels={}
var tabs={}
var current=""
var fold=Button.new()
var stamp=Label.new()
var active_track=Label.new()
var transport=[]
var exit_button:Button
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
	header.add_theme_constant_override("separation",4)
	ui.list.reparent(header)
	tool("☰",L10n.pair("Библиотека клипов","Clip library"),ui.library.open_library)
	ui.list.tooltip_text=L10n.t("Текущий клип")
	tab("clip",L10n.t("Клип"),L10n.t("Создать клип, настроить длительность, FPS и экспорт"),management)
	header.add_child(VSeparator.new())
	var actions={}
	for child in playback.get_children():
		if child is Button:actions[child.text]=child
	tool("−1",L10n.t("Предыдущий кадр"),step.bind(-1))
	for text in ["◀","▶",L10n.t("Пауза"),L10n.t("К основе")]:
		var b=actions[text]
		b.reparent(header)
		transport.append(b)
		b.custom_minimum_size.x=29*scale
		b.focus_mode=Control.FOCUS_NONE
		b.tooltip_text={"◀":L10n.t("Воспроизвести назад"),"▶":L10n.t("Воспроизвести"),L10n.t("Пауза"):L10n.t("Пауза"),L10n.t("К основе"):L10n.t("Остановить и вернуть исходную позу")}[text]
	transport[3].text=L10n.pair("Стоп","Stop")
	transport[3].tooltip_text=L10n.pair("Сбросить пробную позу и оставить клип открытым","Reset the preview pose and keep the clip open")
	exit_button=tool(L10n.pair("Выйти","Exit"),L10n.pair("Закрыть клип и вернуться к рисунку","Close the clip and return to the drawing"),ui.host.edit_screen.leave_motion)
	tool("+1",L10n.t("Следующий кадр"),step.bind(1))
	ui.loop.reparent(header)
	icon(ui.loop,"Loop",L10n.t("Повторять клип"))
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
	tab("channel",L10n.t("Дорожка"),L10n.t("Кадры рисунка, кость, цвет, звук и события"),row_for_channels)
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
	ui.add_theme_constant_override("separation",3)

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
	nav.visible=not ui.is_visible_in_tree()
	if ui.is_visible_in_tree():
		apply_layout()
	else:
		ui.host.workspace.bottom_view.custom_minimum_size.y=100*scale
		current=""

func apply_layout():
	for id in panels:
		panels[id].visible=current==id
		tabs[id].set_pressed_no_signal(current==id)
	ui.status.visible=current!=""
	update_readout()
	if not ui.is_visible_in_tree():return
	ui.host.workspace.bottom_view.custom_minimum_size.y=minf(reserved_height(),ui.get_viewport_rect().size.y*0.30)

# Reserve only the controls actually visible, not a 250/316 px slab.
# The native split keeps its own drag height; this is just a minimum.
func reserved_height():
	var h=header.get_combined_minimum_size().y+8*scale
	if not fold.button_pressed:h+=ui.lane.get_combined_minimum_size().y+3*scale
	if current!="":
		h+=panels[current].get_combined_minimum_size().y+3*scale
		h+=ui.status.get_combined_minimum_size().y+3*scale
	return h
