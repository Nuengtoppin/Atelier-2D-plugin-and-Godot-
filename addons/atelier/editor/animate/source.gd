@tool
extends RefCounted
const L10n = preload("../localization.gd")

var zip
var folder=""
var errors=[]
var warnings=[]
var remaining=48*1024*1024
var count=0

func warn(msg):
	if warnings.size()<100 and not msg in warnings:warnings.append(msg)

func read(path):
	if path.get_extension().to_lower()=="fla":
		zip=ZIPReader.new()
		if zip.open(path)!=OK:
			errors.append(L10n.t("Файл не является ZIP/XFL. Сохраните распакованный XFL в Animate."))
			return {}
	else:folder=path.get_base_dir()
	return xml("DOMDocument.xml")

func xml(path):
	path=path.replace("\\","/")
	if path.begins_with("/") or ":" in path or ".." in path.split("/") or path.get_extension().to_lower()!="xml":
		errors.append(L10n.t("Недопустимый путь XML"))
		return {}
	var bytes
	if zip:
		if not zip.file_exists(path):
			errors.append(L10n.t("Отсутствует ")+path)
			return {}
		bytes=zip.read_file(path)
	else:
		var file=FileAccess.open(folder.path_join(path),FileAccess.READ)
		if not file or file.get_length()>remaining:
			errors.append(L10n.t("Не удалось прочитать ")+path)
			return {}
		bytes=file.get_buffer(file.get_length())
	remaining-=bytes.size()
	if remaining<0 or bytes.is_empty() or "<!DOCTYPE" in bytes.get_string_from_utf8() or "<!ENTITY" in bytes.get_string_from_utf8():
		errors.append(L10n.t("Недопустимый XML или превышен лимит 48 МБ"))
		return {}
	var p=XMLParser.new()
	if p.open_buffer(bytes)!=OK:
		errors.append(L10n.t("Ошибка XML ")+path)
		return {}
	var stack=[{"kids":[]}]
	while true:
		var err=p.read()
		if err==ERR_FILE_EOF:break
		if err!=OK:
			errors.append(L10n.t("Ошибка XML ")+path)
			return {}
		if p.get_node_type()==XMLParser.NODE_ELEMENT:
			count+=1
			if count>150000 or stack.size()>100:
				errors.append(L10n.t("Слишком сложный документ"))
				return {}
			var n={"tag":p.get_node_name().get_slice(":",p.get_node_name().count(":")),"a":{},"kids":[]}
			for i in p.get_attribute_count():n.a[p.get_attribute_name(i)]=p.get_attribute_value(i)
			if n.tag in ["Actionscript","ActionScript","script","filters","MorphShape","DOMSoundItem","DOMVideoItem","DOMBitmapItem","motionObjectXML","DOMComponentInstance"]:
				warn(L10n.t("Пропущено: ")+n.tag)
			stack.back().kids.append(n)
			if not p.is_empty():stack.append(n)
		elif p.get_node_type()==XMLParser.NODE_ELEMENT_END:
			if stack.size()<2 or stack.back().tag!=p.get_node_name().get_slice(":",p.get_node_name().count(":")):
				errors.append(L10n.t("Непарный тег в ")+path)
				return {}
			stack.pop_back()
	if stack.size()!=1 or stack[0].kids.size()!=1:
		errors.append(L10n.t("Незавершённый XML ")+path)
		return {}
	return stack[0].kids[0]

static func child(n,tag):
	for k in n.get("kids",[]):
		if k.tag==tag:return k
	return {"a":{},"kids":[]}

static func children(n,tag):
	return child(n,tag).kids

static func matrix(n):
	var a=child(child(n,"matrix"),"Matrix").a
	return Transform2D(Vector2(float(a.get("a",1)),float(a.get("b",0))),Vector2(float(a.get("c",0)),float(a.get("d",1))),Vector2(float(a.get("tx",0)),float(a.get("ty",0))))
