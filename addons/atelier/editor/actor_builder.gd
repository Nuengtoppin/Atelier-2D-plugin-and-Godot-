@tool
extends RefCounted
const L10n = preload("localization.gd")
const Actor=preload("../runtime/actor.gd")
const Actions=preload("../runtime/motion/actions.gd")
const Behavior=preload("../runtime/motion/behavior_layer.gd")

# Build only from a saved root Figure. Keep its PackedScene instance linked.
static func build(source,id,destination):
	if not destination.begins_with("res://") or not destination.ends_with(".tscn") or FileAccess.file_exists(destination):return L10n.t("Выберите новое имя .tscn")
	if not FileAccess.file_exists(source):return L10n.t("Сначала сохраните исходную Figure")
	var src=load(source)
	if not src is PackedScene:return L10n.t("Нужна сцена Figure")
	var figure=src.instantiate()
	var driver=figure.get_node_or_null("AtelierMotion")
	if not figure is Node2D or not figure.has_meta("atelier_group") or not driver or not driver.clips.has(id):
		figure.free()
		return L10n.t("Сохраните Figure с контроллером AtelierMotion отдельной сценой")
	var clip=driver.clips[id]
	var defs=clip.get("actions",{})
	var errors=Actions.validate(clip,defs)
	errors.append_array(Actions.check_targets(figure,clip))
	var behaviors=Behavior.new()
	behaviors.configure(figure,driver.behavior_presets,defs,0,{})
	errors.append_array(behaviors.scheduler.errors)
	if (not defs and behaviors.scheduler.slots.is_empty()) or errors:
		figure.free()
		return L10n.pair("Сохраните действие или включите пресет.","Record an action or enable a preset.") if not errors else errors[0]
	var actor=Actor.new()
	actor.name="Actor"
	actor.clip_name=id
	figure.name="Figure"
	actor.add_child(figure)
	figure.owner=actor
	var packed=PackedScene.new()
	var err=packed.pack(actor)
	if err==OK:err=ResourceSaver.save(packed,destination)
	actor.free()
	return "" if err==OK else error_string(err)
