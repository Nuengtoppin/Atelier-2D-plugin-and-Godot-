@tool
extends RefCounted
const L10n = preload("../localization.gd")

var zip
var folder=""
var errors=[]
var warnings=[]
var remaining=48*1024*1024
var count=0
var entries={}

# ZIPReader.read_file allocates the advertised uncompressed size before it
# returns. Check the directory first and reject split, encrypted and ZIP64
# archives instead of trusting an extension or a post-decompression check.
func index_archive(file:FileAccess)->bool:
	var size=file.get_length()
	if size<22 or size>128*1024*1024:return false
	var start=maxi(0,size-65557)
	file.seek(start)
	var tail=file.get_buffer(size-start)
	for i in range(tail.size()-22,-1,-1):
		if tail.decode_u32(i)!=0x06054b50 or i+22+tail.decode_u16(i+20)!=tail.size():continue
		var number=tail.decode_u16(i+10)
		if tail.decode_u32(i+4)!=0 or number!=tail.decode_u16(i+8) or number>10000:return false
		var offset=tail.decode_u32(i+16)
		if offset+tail.decode_u32(i+12)!=start+i:return false
		file.seek(offset)
		for _entry in number:
			if file.get_position()+46>start+i:return false
			var data=file.get_buffer(46)
			if data.decode_u32(0)!=0x02014b50 or data.decode_u16(8)&1:return false
			var length=data.decode_u16(28)
			var extra=data.decode_u16(30)+data.decode_u16(32)
			if length>4096 or file.get_position()+length+extra>start+i:return false
			var filename=file.get_buffer(length).get_string_from_utf8()
			if entries.has(filename):return false
			entries[filename]=data.decode_u32(24)
			file.seek(file.get_position()+extra)
		return file.get_position()==start+i and entries.has("DOMDocument.xml")
	return false

func warn(msg):
	if warnings.size()<100 and not msg in warnings:warnings.append(msg)

func read(path):
	var file=FileAccess.open(path,FileAccess.READ)
	if file and file.get_length()>=4 and file.get_32()==0x04034b50:
		if not index_archive(file):
			errors.append(L10n.pair("Не удалось проверить архив FLA. Используйте распакованный XFL.","Cannot validate FLA archive. Use unpacked XFL."))
			return {}
		zip=ZIPReader.new()
		if zip.open(path)!=OK:
			errors.append(L10n.t("Файл не является ZIP/XFL. Сохраните распакованный XFL в Animate."))
			return {}
	elif path.get_extension().to_lower()=="xfl" or path.get_file().to_lower()=="domdocument.xml":
		folder=path.get_base_dir()
	else:
		errors.append(L10n.t("Нет корневого DOMDocument"))
		return {}
	return xml("DOMDocument.xml")

func xml(path):
	path=path.replace("\\","/")
	if path.begins_with("/") or ":" in path or ".." in path.split("/") or path.get_extension().to_lower()!="xml":
		errors.append(L10n.t("Недопустимый путь XML"))
		return {}
	var bytes
	if zip:
		if entries.get(path,0)>remaining:
			errors.append(L10n.t("Недопустимый XML или превышен лимит 48 МБ"))
			return {}
		if not zip.file_exists(path):
			errors.append(L10n.t("Отсутствует ")+path)
			return {}
		bytes=zip.read_file(path)
	else:
		var base=DirAccess.open(folder)
		var part=""
		for segment in path.split("/"):
			part=part.path_join(segment) if part!="" else segment
			if not base or base.is_link(part):
				errors.append(L10n.t("Недопустимый путь XML"))
				return {}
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
