@tool
extends RefCounted
## Detect the encoded format and check the dimensions before allocating pixels.
const L10n=preload("localization.gd")
const MAX_BYTES=64*1024*1024
const MAX_PIXELS=24*1024*1024
const MAX_EDGE=16384

static func format_of(header:PackedByteArray)->String:
	if header.size()>=8 and header.slice(0,8).hex_encode()=="89504e470d0a1a0a":return "png"
	if header.size()>=3 and header.slice(0,3).hex_encode()=="ffd8ff":return "jpeg"
	return ""

static func dimensions(f:FileAccess,kind:String)->Vector2i:
	f.big_endian=true
	if kind=="png" and f.get_length()>=33:
		f.seek(8)
		if f.get_32()==13 and f.get_32()==0x49484452:
			return Vector2i(f.get_32(),f.get_32())
	if kind=="jpeg":
		f.seek(2)
		for _block in 4096:
			if f.get_position()+4>f.get_length() or f.get_8()!=255:break
			var marker:=f.get_8()
			while marker==255 and f.get_position()<f.get_length():marker=f.get_8()
			if marker==0xda or marker==0xd9:break
			if marker==1 or (marker>=0xd0 and marker<=0xd7):continue
			var end:=f.get_position()+f.get_16()
			if end>f.get_length() or end<=f.get_position():break
			if marker in [0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf] and end>=f.get_position()+6:
				f.get_8()
				var height:=f.get_16()
				return Vector2i(f.get_16(),height)
			f.seek(end)
	return Vector2i.ZERO

static func read(path:String)->Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<8 or file.get_length()>MAX_BYTES:
		return {"error":L10n.pair("Не удалось прочитать файл (до 64 МБ).","Cannot read file (64 MB limit).")}
	var kind:=format_of(file.get_buffer(8))
	var size:=dimensions(file,kind)
	if size.x<=0 or size.y<=0 or size.x>MAX_EDGE or size.y>MAX_EDGE or size.x*size.y>MAX_PIXELS:
		return {"error":L10n.pair("Неверный PNG/JPEG или размер превышает 24 Мп / 16384 px.","Invalid PNG/JPEG or image exceeds 24 MP / 16384 px.")}
	file.seek(0)
	var bytes:=file.get_buffer(file.get_length())
	var image:=Image.new()
	var result:=image.load_png_from_buffer(bytes) if kind=="png" else image.load_jpg_from_buffer(bytes)
	if result!=OK or image.is_empty() or image.get_size()!=size:
		return {"error":L10n.pair("Не удалось декодировать PNG/JPEG.","Cannot decode PNG/JPEG.")}
	return {"image":image,"size":Vector2(size),"warnings":PackedStringArray()}
