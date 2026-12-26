@tool
extends Resource
## A self-contained, lossless Godot subresource. No dependency on an editor
## machine, import cache, or the continued existence of the source file.

@export_storage var texture:PortableCompressedTexture2D
@export_storage var rect:Rect2
@export_storage var filename:String

func encode(image:Image,area:Rect2,path:String)->bool:
	if not image or image.is_empty() or not area.has_area():return false
	texture=PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer=true
	texture.create_from_image(image,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	filename=path.get_file()
	resource_name=filename
	rect=area
	return texture.get_size()==Vector2(image.get_size())
