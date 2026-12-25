@tool
extends RefCounted
## Only localize presentation strings. Keep scene IDs, action IDs and user labels intact.
## Keep the standalone runtime independent of editor scripts and project translations.
static func is_russian() -> bool:
	var locale := TranslationServer.get_tool_locale() if Engine.is_editor_hint() else TranslationServer.get_locale()
	return locale.replace("-", "_").get_slice("_", 0).to_lower() == "ru"

static func pair(ru: String, en: String) -> String:
	return ru if is_russian() else en

static func t(message: String) -> String:
	if is_russian():
		return message
	return EN.get(message, message)

const EN = {
	"Альфа %": "Alpha %",
	"Видимость": "Visibility",
	"Для контакта нужны две замкнутые выпуклые формы до 100 000 пар вершин.": "Contact requires two closed convex shapes with at most 100,000 vertex pairs.",
	"Дорожка занята · ": "Track in use · ",
	"Защита от переворота ячеек · %d%%": "Cell flip protection · %d%%",
	"Звук": "Audio",
	"Зона требует выпуклого замкнутого контура (до 512 отсчётов).": "A zone needs a closed convex path (up to 512 samples).",
	"Изменены опоры. Перепривяжите поверхность.": "Anchors changed. Rebind the surface.",
	"Изменилось число узлов. Назначьте шов заново.": "Node count changed. Reassign the seam.",
	"Импульс": "Impulse",
	"Источник закреплён ключом; опора может уступить.": "Source locked by a key. The anchor may yield.",
	"Контур направляющей отсутствует.": "Guide path missing.",
	"Линейно": "Linear",
	"Масштаб X": "Scale X",
	"Масштаб Y": "Scale Y",
	"Направляющая недоступна или замкнут цикл.": "Guide unavailable or circular link.",
	"Нарушена привязка концов стыка.": "Stitch endpoint binding broken.",
	"Неполная сила допускает зазор или пересечение. Для контакта задайте 100%.": "Partial strength allows gaps or overlaps. Set 100% for contact.",
	"Нет объекта · ": "Missing object · ",
	"Нет рисунка · ": "No drawing · ",
	"Нет цели: ": "Missing target: ",
	"Нужно имя и хотя бы одна дорожка · ": "A name and at least one track are required · ",
	"Обе стороны удерживаются; поправка равна нулю.": "Both sides are pinned. Correction is zero.",
	"Один раз": "Once",
	"Отверстие или некорректное отсечение. Сохранена исходная заливка.": "Hole or invalid clipping. Original fill retained.",
	"Параметр": "Parameter",
	"Парная зона · опора": "Paired zone · anchor",
	"Парная зона: исходный узел изменился.": "The paired zone’s source node changed.",
	"Парная зона: контур или порядок целевых узлов изменился.": "Paired zone: target path or node order changed.",
	"Парная зона: конфликт или недоступная направляющая.": "Paired zone: conflict or missing guide.",
	"Парная зона: направляющая потеряна.": "Paired zone · missing guide.",
	"Парная зона: не удалось сопоставить материал границы.": "Could not match the paired zone’s boundary material.",
	"Парная зона: нужна выпуклая замкнутая опора до 512 отсчётов.": "Paired zone · requires a convex closed support with at most 512 samples.",
	"Парная зона: нулевой масштаб.": "Paired zone: zero scale.",
	"Парная зона: отключите Warp, мягкий контур, поверхность и стыки; целевая сетка пока не поддержана.": "Paired zone: disable Warp, soft path, surface and stitches. Target meshes are not yet supported.",
	"Парная зона: повтор ID целевого узла.": "Paired zone · duplicate target node ID.",
	"Парная зона: пока только одна пара на Figure.": "Only one paired zone per Figure is supported for now.",
	"Парная зона: связь недоступна.": "Paired zone: link unavailable.",
	"Парная зона: эта поправка нарушит выпуклость опоры; уменьшите силу или смещение.": "Paired zone: this correction would make the anchor nonconvex. Reduce strength or offset.",
	"Плавно": "Ease",
	"Поворот °": "Rotation °",
	"Потерян или повторён ID · ": "Missing or duplicate ID · ",
	"Потеряна дорожка · ": "Missing track · ",
	"Проверьте Figure/AtelierMotion и имя клипа": "Check Figure/AtelierMotion and clip name",
	"Проверьте ID · ": "Check ID · ",
	"Проверьте границы · ": "Check bounds · ",
	"Проверьте назначение · ": "Check assignment · ",
	"Проверьте направляющую стыка.": "Check the stitch guide.",
	"Проверьте стыки · ": "Check stitches · ",
	"Рисунок": "Drawing",
	"С задержкой": "Delayed",
	"Своя": "Custom",
	"Сетка или её топология изменились. Снимите и назначьте крепление заново.": "The mesh or its topology changed. Remove and reattach the anchor.",
	"Слишком короткий путь.": "Path too short.",
	"Событие": "Event",
	"Туда и обратно": "Ping-pong",
	"Узел шва изменился. Проверьте назначение.": "Seam node changed. Check the assignment.",
	"Цвет": "Color",
	"Цикл": "Loop",
	"Шов": "Seam",
	"Шов уступил ключу с более высоким приоритетом.": "Seam yielded to a higher-priority key.",
}
