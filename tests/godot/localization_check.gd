@tool
extends RefCounted

const EditorText = preload("res://addons/atelier/editor/localization.gd")
const RuntimeText = preload("res://addons/atelier/runtime/localization.gd")

static func check(h):
	var tree = h.get_tree()
	for i in 300:
		await tree.process_frame
		if EditorInterface.get_edited_scene_root() != null:
			break
	await preload("edit21_inspector_check.gd").frames(tree, 30)
	var code = TranslationServer.get_tool_locale().get_slice("_", 0)
	var ru = code == "ru"
	var args = OS.get_cmdline_args()
	if "--language" in args:
		assert(code == args[args.find("--language") + 1].get_slice("_", 0))
	var labels = {"draw":"Рисунок", "rig":"Риг", "deform":"Деформация", "motion":"Движение"} if ru else {"draw":"Draw", "rig":"Rig", "deform":"Deform", "motion":"Motion"}
	var w = h.edit_screen
	for id in labels:
		assert(w.category_buttons[id].text == labels[id])
	# The Draw view and the Layer selection target have different purposes.
	var targets := ["Слой", "Кривая", "Заливка", "Штрих", "Папка"] if ru else ["Layer", "Curve", "Fill", "Stroke", "Folder"]
	assert(w.targets.item_count == targets.size())
	for i in targets.size():
		assert(w.targets.get_item_text(i) == targets[i], str([code, i, w.targets.get_item_text(i)]))
	print("PASS editor locale ", code, " selects all four presets and all five canvas selection targets")
	var format = RegEx.new()
	assert(format.compile("%[-+0-9.]*[sdif%]") == OK)
	for catalog in [EditorText.EN, RuntimeText.EN]:
		for original in catalog:
			var translated = catalog[original]
			assert(not translated.is_empty())
			var source_tokens = format.search_all(original).map(func(m): return m.get_string())
			var target_tokens = format.search_all(translated).map(func(m): return m.get_string())
			assert(source_tokens == target_tokens, original)
	print("PASS catalog formatting parameters preserved")
	var scene = EditorInterface.get_edited_scene_root()
	assert(scene.get_node("Знак") != null and scene.get_node("Голова/Глаза/Закрыты") != null)
	assert(EditorText.t("Studio") == "Studio" and RuntimeText.t("blink") == "blink")
	print("PASS scene paths and action IDs stay unchanged")
	tree.quit()
