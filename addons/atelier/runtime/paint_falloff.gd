@tool
extends RefCounted
## Normalized progress between two anchors. The remaining influence of
## the first anchor is 1 - weight(). No dependency on paint or geometry.
enum Mode { LINEAR, SMOOTH, GAUSSIAN }
const DEFAULT_SIGMA=0.4

static func width(sigma:float)->float:
	return clampf(sigma,0.1,1.0) if is_finite(sigma) else DEFAULT_SIGMA

static func weight(u:float,mode:Mode,sigma:float=DEFAULT_SIGMA)->float:
	if is_nan(u) or u<=0.0:return 0.0
	if u>=1.0:return 1.0
	match mode:
		Mode.SMOOTH:return u*u*(3.0-2.0*u)
		Mode.GAUSSIAN:
			var s=width(sigma)
			var k=-0.5/(s*s)
			return (1.0-exp(k*u*u))/(1.0-exp(k))
	return u
