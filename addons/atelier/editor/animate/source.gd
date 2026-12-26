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
var directory_fix:={}
var temporary:=""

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
		var actual=start+i-offset
		var declared=tail.decode_u32(i+12)
		if actual<46 or declared<actual or declared-actual>65535:return false
		file.seek(offset)
		for _entry in number:
			if file.get_position()+46>start+i:return false
			var data=file.get_buffer(46)
			if data.decode_u32(0)!=0x02014b50 or data.decode_u16(8)&1:return false
			var length=data.decode_u16(28)
			var extra=data.decode_u16(30)+data.decode_u16(32)
			if length>4096 or file.get_position()+length+extra>start+i:return false
			var raw_name=file.get_buffer(length)
			var filename=raw_name.get_string_from_utf8()
			if entries.has(filename):return false
			entries[filename]=data.decode_u32(24)
			# Some repacked FLA files retain a stale directory byte count.
			# Require an exact index and matching local file headers before
			# correcting that one field in a private, temporary copy.
			if declared!=actual:
				var resume=file.get_position()
				var local=data.decode_u32(42)
				if local+30+length>offset:return false
				file.seek(local)
				var head=file.get_buffer(30)
				if head.decode_u32(0)!=0x04034b50 or head.decode_u16(6)!=data.decode_u16(8) or head.decode_u16(6)&8:return false
				if head.decode_u16(8)!=data.decode_u16(10) or head.slice(14,26)!=data.slice(16,28):return false
				if head.decode_u16(26)!=length or file.get_buffer(length)!=raw_name:return false
				if file.get_position()+head.decode_u16(28)+data.decode_u32(20)>offset:return false
				file.seek(resume)
			file.seek(file.get_position()+extra)
		if file.get_position()!=start+i or not entries.has("DOMDocument.xml"):return false
		if declared!=actual:directory_fix={"position":start+i+12,"length":actual}
		return true
	return false

func checked_copy(file):
	var output=FileAccess.create_temp(FileAccess.READ_WRITE,"atelier-fla","fla",true)
	if not output:return false
	temporary=output.get_path_absolute()
	file.seek(0)
	while file.get_position()<file.get_length():
		var block=file.get_buffer(mini(1024*1024,file.get_length()-file.get_position()))
		if block.is_empty() or not output.store_buffer(block):return false
	output.seek(directory_fix.position)
	var ok=output.store_32(directory_fix.length)
	output.close()
	return ok

func close():
	if zip:
		zip.close()
		zip=null
	if temporary!="":
		DirAccess.remove_absolute(temporary)
		temporary=""

func warn(msg):
	if warnings.size()<100 and not msg in warnings:warnings.append(msg)

func read(path):
	var file=FileAccess.open(path,FileAccess.READ)
	if file and file.get_length()>=4 and file.get_32()==0x04034b50:
		if not index_archive(file):
			errors.append(L10n.pair("Не удалось проверить архив FLA. Используйте распакованный XFL.","Cannot validate FLA archive. Use unpacked XFL."))
			return {}
		if not directory_fix.is_empty():
			if not checked_copy(file):
				errors.append(L10n.pair("Не удалось создать временную копию FLA.","Could not create a temporary FLA copy."))
				return {}
			path=temporary
			warn(L10n.pair("FLA · длина каталога ZIP исправлена во временной копии. Исходник сохранён.","FLA · corrected ZIP directory length in a temporary copy. Source preserved."))
		zip=ZIPReader.new()
		if zip.open(path)!=OK:
			zip=null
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
