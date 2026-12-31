class_name OfficeSeatPoses
## Sitting poses for vehicles, made from the chair sit ("m_sit") with the arms and legs re-aimed:
##
## - "m_drive": in a car, hands at ten-to-two on the steering wheel, feet forward on the pedals.
## - "m_ride":  astride a motorbike, knees out round the tank, feet back on the pegs, hands on the grips.
## - "m_rick":  on a rickshaw's front bench, feet forward on the floor, hands wide on the handlebar.
##
## ClipLib clips are global rotation deltas in rig space (+Y up, +Z the way the body faces, +X its left),
## applied on top of the T-pose, so a limb is aimed by the turn from its rest direction to where it
## should point. Each pose is one frame.

const REST := {"leftUpperArm": Vector3(1, 0, 0), "leftLowerArm": Vector3(1, 0, 0), "leftHand": Vector3(1, 0, 0),
	"leftUpperLeg": Vector3(0, -1, 0), "leftLowerLeg": Vector3(0, -1, 0)}

## Where each limb points (left side; the right is mirrored), rig space.
const POSES := {
	"m_drive": {"leftUpperArm": Vector3(0.12, -0.55, 0.82), "leftLowerArm": Vector3(-0.32, 0.22, 0.92),
		"leftUpperLeg": Vector3(0.1, 0.05, 1.0), "leftLowerLeg": Vector3(0.04, -0.78, 0.62)},
	"m_ride": {"leftUpperArm": Vector3(0.22, -0.5, 0.84), "leftLowerArm": Vector3(0.12, -0.25, 0.96),
		"leftUpperLeg": Vector3(0.32, -0.38, 0.87), "leftLowerLeg": Vector3(0.06, -0.86, -0.5)},
	"m_rick": {"leftUpperArm": Vector3(0.3, -0.55, 0.78), "leftLowerArm": Vector3(0.18, -0.15, 0.97),
		"leftUpperLeg": Vector3(0.2, 0.0, 1.0), "leftLowerLeg": Vector3(0.05, -0.9, 0.42)},
}


static func ensure() -> void:
	if ClipLib.has("m_ride") or not ClipLib.has("m_sit"): return
	var sit: ClipLib.Clip = ClipLib.get_clip("m_sit")
	var s := sit.sample(0.5)
	for pname in POSES:
		var frame: Dictionary = (s[0] as Dictionary).duplicate()
		var aims: Dictionary = POSES[pname]
		for bone in aims:
			var d: Vector3 = (aims[bone] as Vector3).normalized()
			var q := Quaternion(REST[bone], d)
			frame[bone] = q
			var rb := String(bone).replace("left", "right")
			frame[rb] = Quaternion(REST[bone] * Vector3(-1, 1, 1), d * Vector3(-1, 1, 1))
			if String(bone) == "leftLowerArm":       # wrists straight along the forearm
				frame["leftHand"] = q; frame["rightHand"] = frame[rb]
			if String(bone) == "leftLowerLeg":       # feet flat, as they rest
				for f in ["leftFoot", "rightFoot", "leftToes", "rightToes"]: frame[f] = Quaternion()
		var c := ClipLib.Clip.new()
		c.name = pname; c.length = 1.0
		c.frames = [frame]; c.hip = [s[1]]
		ClipLib.clips[pname] = c
