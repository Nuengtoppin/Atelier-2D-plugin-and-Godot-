@tool
extends Node
## Snapshot the same ordered Art list as Edit. No grid, reference, selection,
## rig overlay, or host-game nodes participate in this draw pass.
const L10n=preload("localization.gd")
const Sink=preload("../runtime/screen_renderer.gd")
const Raster=preload("svg_raster.gd")
var files
var confirm:=ConfirmationDialog.new()
var resolution:=OptionButton.new()
var picker:=EditorFileDialog.new()
var document
var flatten:=false
var running:=false
var area:Rect2

func setup(owner_files):
	files=owner_files
	files.add_child(self)
	add_child(confirm)
	add_child(picker)
	confirm.add_child(resolution)
	confirm.confirmed.connect(approved)
	picker.access=EditorFileDialog.ACCESS_FILESYSTEM
	picker.file_mode=EditorFileDialog.FILE_MODE_SAVE_FILE
	picker.filters=PackedStringArray(["*.png ; PNG"])
	picker.title=L10n.pair("Экспорт PNG","Export PNG")
	picker.file_selected.connect(render)

func busy()->bool:
	return running or confirm.visible or picker.visible

func problem(text:String):
	files.message(text,"",true)

func bounds():
	var box=null
	for art in files.screen.canvas.visible_art():
		var extent=files.host.frame.bounds(art,true)
		if extent!=null:box=extent if box==null else box.merge(extent)
	if box==null:return null
	if document.has_meta("atelier_document_size") or document.has_meta("animate_stage"):
		var size=document.get_meta("atelier_document_size",document.get_meta("animate_stage",Vector2.ZERO))
		if size is Vector2 and size.is_finite() and size.x>0 and size.y>0:box=box.merge(Rect2(Vector2.ZERO,size))
	return Rect2(box.position.floor(),box.end.ceil()-box.position.floor())

static func fits(size:Vector2)->bool:
	return size.is_finite() and size.x>0 and size.y>0 and size.x<=Raster.MAX_SIDE and size.y<=Raster.MAX_SIDE and size.x*size.y<=Raster.MAX_PIXELS

func choose(as_copy:bool):
	if files.busy() or not files.can_switch():return
	document=EditorInterface.get_edited_scene_root()
	if not document is Node2D or document!=files.screen.canvas.scene:return
	var box=bounds()
	if box==null:
		problem(L10n.pair("Нет видимых художественных слоёв.","No visible artwork."))
		return
	area=box
	flatten=as_copy
	resolution.clear()
	var chosen:=-1
	for scale in [1.0,2.0,3.0,4.0,8.0,0.5,0.25,0.125]:
		var pixels=(area.size*scale).ceil()
		if not fits(pixels):continue
		if chosen<0:chosen=resolution.item_count
		resolution.add_item("%s×  ·  %d × %d px  ·  RGBA"%[scale,pixels.x,pixels.y])
		resolution.set_item_metadata(resolution.item_count-1,scale)
	if chosen<0:
		problem(L10n.pair("Рисунок превышает лимит 8192 px / 16 Мп.","Artwork exceeds 8192 px / 16 MP limit."))
		return
	resolution.select(chosen)
	confirm.title=L10n.pair("Свести в один слой · новая копия","Flatten to One Layer · New Copy") if flatten else L10n.pair("Экспорт PNG","Export PNG")
	confirm.dialog_text=L10n.pair("Видимые слои текущего кадра, без подложки.","Visible artwork in this frame, without the reference.")
	confirm.ok_button_text=L10n.pair("Создать копию","Create Copy") if flatten else L10n.pair("Сохранить как…","Save As…")
	confirm.popup_centered_clamped()

func basename()->String:
	var title=document.scene_file_path.get_file().get_basename()
	return title if title!="" else "Artwork"

func approved():
	if not is_instance_valid(document) or document!=EditorInterface.get_edited_scene_root():return
	if flatten:
		render.call_deferred("")
	else:
		picker.current_file=basename()+".png"
		picker.popup_centered_ratio(0.7)

func paint(surface:Node2D,xf:Transform2D):
	if not is_instance_valid(document) or document!=files.screen.canvas.scene:return
	for art in files.screen.canvas.visible_art():
		var sink=Sink.new(surface,xf*art.global_transform,files.screen.canvas.tint_for(art),art.smoothing_enabled())
		art.render_to(sink,true)

# Canvas compositing stores premultiplied RGB. PNG and Image layers take
# straight alpha. Avoid a dark fringe when a saved edge is composited again.
static func straight_alpha(image:Image):
	image.convert(Image.FORMAT_RGBA8)
	var pixels:=image.get_data()
	for i in range(3,pixels.size(),4):
		var alpha:=pixels[i]
		if alpha==255 or alpha==0:continue
		var factor:=255.0/alpha
		for c in range(i-3,i):pixels[c]=mini(255,roundi(pixels[c]*factor))
	image.set_data(image.get_width(),image.get_height(),false,Image.FORMAT_RGBA8,pixels)

func render(path:String):
	if running or not is_instance_valid(document) or document!=EditorInterface.get_edited_scene_root() or not files.can_switch():return
	if not flatten and path.get_extension().to_lower()!="png":
		problem(L10n.pair("Выберите имя с расширением .png.","Choose a filename ending in .png."))
		return
	if DisplayServer.get_name()=="headless":
		problem(L10n.pair("Для экспорта PNG нужен графический режим.","PNG export requires a graphics display."))
		return
	var size:Vector2=(area.size*resolution.get_selected_metadata()).ceil()
	if not fits(size) or bounds()!=area:
		problem(L10n.pair("Границы рисунка изменились. Повторите экспорт.","Artwork bounds changed. Please export again."))
		return
	running=true
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(size)
	viewport.transparent_bg=true
	viewport.disable_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	var surface:=Node2D.new()
	var xf:=Transform2D.IDENTITY.translated(-area.position).scaled(size/area.size)
	surface.draw.connect(paint.bind(surface,xf))
	viewport.add_child(surface)
	add_child(viewport)
	await RenderingServer.frame_post_draw
	var image=viewport.get_texture().get_image()
	viewport.queue_free()
	running=false
	if not is_instance_valid(document) or document!=EditorInterface.get_edited_scene_root():return
	if image==null or image.is_empty() or not image.get_used_rect().has_area():
		problem(L10n.pair("Нет видимых пикселей. Файл не создан.","No visible pixels. No file was created."))
		return
	straight_alpha(image)
	if flatten:
		if not files.start_document():return
		files.plans.append({"mode":"image","path":basename()+"_flat.png","warnings":PackedStringArray(),
			"pixels":{"image":image,"size":area.size,"origin":Vector2.ZERO}})
		files.save_document()
	elif image.save_png(path)==OK:
		var local:=ProjectSettings.localize_path(path)
		if local.begins_with("res://"):EditorInterface.get_resource_filesystem().update_file(local)
		files.message("PNG · %d × %d · %s"%[image.get_width(),image.get_height(),path.get_file()],path)
	else:problem(L10n.pair("Не удалось сохранить PNG.","Could not save PNG."))
