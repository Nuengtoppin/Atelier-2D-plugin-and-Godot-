@tool
extends Resource

## A portable, embedded width resource. Positions use a fraction of path length,
## so a shared preset never contains point IDs belonging to another shape.
@export_storage var id: String
@export_storage var title: String
@export_storage var smooth:=true
@export_storage var points:Array=[]
