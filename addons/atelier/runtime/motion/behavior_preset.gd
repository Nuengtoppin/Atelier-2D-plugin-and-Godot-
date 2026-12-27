@tool
extends Resource
## Targets refer to stable SharedParameter IDs or a named Action in the current clip.
enum Target { ACTION, PARAMETER, XY }
enum Trigger { AUTO, MANUAL, EVENT }
enum Playback { ONCE, CYCLE, SWING }
enum Finish { RELEASE, HOLD }

@export var id: String = ""
@export var enabled: bool = true
@export var target: Target = Target.ACTION
@export var target_id: String = ""
@export var y_id: String = ""
@export var trigger: Trigger = Trigger.MANUAL
@export var event: String = ""
@export var playback: Playback = Playback.ONCE
@export var finish: Finish = Finish.RELEASE
@export_range(0.01,3600,0.01,"or_greater") var duration: float = 1.0
@export_range(0.01,20,0.01,"or_greater") var rate: float = 1.0
@export var interval: Vector2 = Vector2.ZERO
@export var cooldown: float = 0.0
@export_range(0.0,10.0,0.01,"or_greater") var release_seconds: float = 0.0
@export var seed: int = 0
@export var from_value: Vector2 = Vector2.ZERO
@export var to_value: Vector2 = Vector2.ONE
@export_enum("linear","ease","pulse","hold","custom") var transition: String = "linear"
@export var curve: Curve

func valid_settings() -> bool:
	if not id.is_valid_identifier() or target_id.is_empty():
		return false
	if not is_finite(duration) or not is_finite(rate) or duration<=0 or rate<=0:
		return false
	if not is_finite(duration/rate) or duration/rate<0.001:
		return false
	if not interval.is_finite() or interval.x<0 or interval.y<interval.x or not is_finite(cooldown) or cooldown<0:
		return false
	if not is_finite(release_seconds) or release_seconds<0:
		return false
	if not from_value.is_finite() or not to_value.is_finite():
		return false
	if target==Target.ACTION and (from_value.x<0 or from_value.x>1 or to_value.x<0 or to_value.x>1):
		return false
	if trigger==Trigger.EVENT and event.strip_edges().is_empty():
		return false
	return transition!="custom" or curve!=null
