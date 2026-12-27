@tool
extends Resource

## A Figure-local material. The per-path toggle, cold mode, temperature
## samples, attachments and transient solver state never enter the asset.
@export_storage var id:String
@export_storage var title:String
@export_storage var settings:Dictionary
