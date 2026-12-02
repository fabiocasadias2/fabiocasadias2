class_name ClipsSkills
extends RefCounted
## Clips (dados) dos 10 dribles (InputHub.skill_gesture). Autorados com o pé DIREITO (params.foot = "E" espelha).
## Cada drible tem contact_time(s) — o motor move a bola em cada sinal contact/contact_at(i, osso).
## Deslocamento em "hips" x/z (root motion: com extract_root_motion o motor recebe via consume_root_motion()).


static func aliases() -> Dictionary:
	return {"step_over": "pedalada", "elastico_drible": "elastico", "lencol": "chapeu", "flick": "chapeu",
		"nutmeg": "caneta", "marseille": "roleta", "cut": "corte", "cruyff": "corte", "burst": "arrancada",
		"rainbow": "lambreta", "body_feint": "finta_corpo", "finta": "finta_corpo", "drag_back": "puxada"}


const D := {"Hips": [-8, 0, 0], "Spine": [-6, 0, 0], "Chest": [-3, 0, 0], "Neck": [-4, 0, 0], "Head": [-12, 0, 0],
	"UpperArmL": [5, 0, 10], "ForearmL": [35, 0, 0], "HandL": [0, 0, 0],
	"UpperArmR": [5, 0, -10], "ForearmR": [35, 0, 0], "HandR": [0, 0, 0],
	"ThighL": [16, 4, 5], "ShinL": [-28, 0, 0], "FootL": [10, -4, -4],
	"ThighR": [16, -4, -5], "ShinR": [-28, 0, 0], "FootR": [10, 4, 4]}


static func _d(over: Dictionary) -> Dictionary:
	var o: Dictionary = D.duplicate()
	for k: Variant in over:
		o[k] = over[k]
	return o


static func defs() -> Dictionary:
	return {
		"pedalada": {"cat": "drible", "dur": 0.95, "contact": [0.7], "cbones": ["FootL"], "look": 0.4, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.2, {"Hips": [-8, 15, 4], "Spine": [-6, 0, 6], "ThighR": [45, 0, -15], "ShinR": [-60, 0, 0], "FootR": [0, 0, 0],
				"ThighL": [18, 4, 2], "ShinL": [-32, 0, 0], "UpperArmL": [5, 0, -15], "UpperArmR": [10, 0, 20],
				"hips": [-0.05, 0, 0]}],
			[0.38, {"Hips": [-10, -10, -8], "Spine": [-6, -6, -8], "Chest": [-3, 0, -6], "Head": [-14, -8, 4],
				"ThighR": [40, 0, 25], "ShinR": [-55, 0, 0], "UpperArmL": [5, 0, -35], "UpperArmR": [0, 0, 10],
				"hips": [0.04, 0, 0]}],
			[0.52, {"Hips": [-10, -6, -10], "ThighR": [10, 0, 22], "ShinR": [-35, 0, 0], "FootR": [8, 0, 0],
				"ThighL": [20, 0, 8], "ShinL": [-36, 0, 0], "hips": [0.14, 0, 0]}],
			[0.7, {"_e": "snap", "Hips": [-10, 10, 6], "Spine": [-6, 4, 6], "Chest": [-3, 0, 4], "Head": [-14, 8, 0],
				"ThighL": [30, 0, -8], "ShinL": [-40, 0, 0], "FootL": [-15, 20, 0],
				"ThighR": [10, 0, 12], "ShinR": [-30, 0, 0], "UpperArmL": [5, 0, -5], "UpperArmR": [5, 0, 25],
				"hips": [0.06, 0, 0]}],
			[0.95, _d({"hips": [-0.12, 0, -0.15]})],
		]},
		"elastico": {"cat": "drible", "dur": 0.8, "contact": [0.28, 0.46], "cbones": ["FootR", "FootR"], "look": 0.4, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.12, {"Hips": [-8, 6, 0], "ThighR": [25, 10, 10], "ShinR": [-30, 0, 0], "FootR": [5, 25, 0]}],
			[0.28, {"Hips": [-8, 0, -8], "Spine": [-6, 0, -6], "Head": [-12, -6, 0], "ThighR": [28, 0, 22],
				"ShinR": [-28, 0, 0], "FootR": [0, 15, 0], "UpperArmL": [5, 0, -12], "hips": [0.04, 0, 0]}],
			[0.46, {"_e": "snap", "Hips": [-8, 12, 10], "Spine": [-6, 4, 8], "Head": [-12, 10, 0], "ThighR": [28, -20, -14],
				"ShinR": [-30, 0, 0], "FootR": [5, -35, 0], "UpperArmL": [5, 0, 4], "UpperArmR": [5, 0, 20],
				"hips": [0.0, 0, 0]}],
			[0.62, {"Hips": [-10, 6, 12], "Spine": [-6, 0, 6], "ThighR": [10, 0, -6], "ShinR": [-30, 0, 0], "FootR": [10, 0, 0],
				"ThighL": [30, 0, 10], "ShinL": [-45, 0, 0], "hips": [-0.25, 0, -0.05]}],
			[0.8, _d({"hips": [-0.35, 0, -0.1]})],
		]},
		"chapeu": {"cat": "drible", "dur": 0.9, "contact": [0.32, 0.55], "cbones": ["FootR", "FootR"], "look": 0.3, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.15, {"ThighR": [40, 0, 0], "ShinR": [-55, 0, 0], "FootR": [20, 0, 0]}],
			[0.32, {"ThighR": [15, 0, 0], "ShinR": [-50, 0, 0], "FootR": [10, 0, 0], "Hips": [-6, 0, 0]}],
			[0.55, {"_e": "snap", "Hips": [4, 0, 0], "Spine": [2, 0, 0], "Head": [10, 0, 0], "ThighR": [55, 0, 0],
				"ShinR": [-20, 0, 0], "FootR": [30, 0, 0], "UpperArmL": [10, 0, -30], "UpperArmR": [10, 0, 30],
				"FootL": [-15, 0, 0], "hips": [0, 0.04, 0]}],
			[0.75, {"Hips": [-8, 0, 0], "Head": [0, 0, 0], "ThighR": [20, 0, -4], "ShinR": [-40, 0, 0], "FootR": [0, 0, 0],
				"ThighL": [-10, 0, 4], "ShinL": [-35, 0, 0], "FootL": [-5, 0, 0], "hips": [0, 0, -0.2]}],
			[0.9, _d({"hips": [0, 0, -0.35]})],
		]},
		"caneta": {"cat": "drible", "dur": 0.7, "contact": [0.42], "cbones": ["FootR"], "look": 0.4, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.18, {"Hips": [-8, -10, 0], "Spine": [-6, -4, 0], "ThighR": [-10, -25, 6], "ShinR": [-50, 0, 0],
				"FootR": [5, -30, 0], "UpperArmL": [10, 0, -20], "UpperArmR": [-10, 0, 10]}],
			[0.42, {"_e": "snap", "Hips": [-12, 6, 0], "Spine": [-10, 2, 0], "ThighR": [28, -20, 0], "ShinR": [-25, 0, 0],
				"FootR": [5, -30, 0]}],
			[0.58, {"Hips": [-12, 0, 0], "ThighR": [10, 0, -4], "ShinR": [-35, 0, 0], "FootR": [0, 0, 0],
				"ThighL": [35, 0, 4], "ShinL": [-50, 0, 0], "hips": [0, 0, -0.25]}],
			[0.7, _d({"hips": [0, 0, -0.35]})],
		]},
		"roleta": {"cat": "drible", "dur": 1.0, "contact": [0.22, 0.55], "cbones": ["FootR", "FootL"], "look": 0.0, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.12, {"Hips": [-6, 10, 0], "ThighR": [35, 0, -4], "ShinR": [-50, 0, 0], "FootR": [15, 0, 0]}],
			[0.22, {"Hips": [-6, 35, 0], "ThighR": [10, 0, -4], "ShinR": [-45, 0, 0], "FootR": [10, 0, 0],
				"UpperArmL": [5, 0, -40], "UpperArmR": [5, 0, 40]}],
			[0.4, {"Hips": [-6, 120, 0], "ThighR": [5, 0, 10], "ShinR": [-30, 0, 0], "FootR": [5, 0, 0],
				"ThighL": [35, 0, 4], "ShinL": [-50, 0, 0], "FootL": [15, 0, 0], "hips": [0, 0, -0.08]}],
			[0.55, {"Hips": [-6, 200, 0], "ThighL": [0, 0, -6], "ShinL": [-45, 0, 0], "FootL": [10, 0, 0], "hips": [0, 0, -0.12]}],
			[0.75, {"Hips": [-8, 290, 0], "ThighR": [25, 0, -4], "ShinR": [-40, 0, 0], "FootR": [10, 0, 0],
				"ThighL": [10, 0, 6], "ShinL": [-30, 0, 0], "hips": [0, 0, -0.2]}],
			[1.0, _d({"Hips": [-8, 360, 0], "hips": [0, 0, -0.3]})],
		]},
		"corte": {"cat": "drible", "dur": 0.8, "contact": [0.38], "cbones": ["FootR"], "look": 0.3, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.16, {"Hips": [-4, -14, 4], "Spine": [0, -4, 0], "ThighR": [-25, 0, 6], "ShinR": [-80, 0, 0], "FootR": [-30, 0, 0],
				"ThighL": [24, 0, 6], "ShinL": [-30, 0, 0], "UpperArmL": [15, 0, -40], "UpperArmR": [-20, 0, 25]}],
			[0.38, {"_e": "snap", "Hips": [-10, 25, 8], "Spine": [-6, 6, 6], "Head": [-14, 12, 0],
				"ThighR": [20, -30, -25], "ShinR": [-35, 0, 0], "FootR": [5, -45, 0], "UpperArmL": [5, 0, -20],
				"UpperArmR": [10, 0, 25]}],
			[0.56, {"Hips": [-12, 30, 10], "ThighR": [5, 0, -10], "ShinR": [-35, 0, 0], "FootR": [5, 0, 0],
				"ThighL": [35, 0, 12], "ShinL": [-50, 0, 0], "hips": [-0.22, 0, 0]}],
			[0.8, _d({"hips": [-0.4, 0, -0.05]})],
		]},
		"arrancada": {"cat": "drible", "dur": 0.75, "contact": [0.14], "cbones": ["FootR"], "look": 0.3, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.14, {"_e": "snap", "Hips": [-14, 0, 0], "Spine": [-10, 0, 0], "ThighR": [30, 0, -2], "ShinR": [-20, 0, 0],
				"FootR": [-40, 0, 0], "UpperArmL": [40, 0, 10], "UpperArmR": [-30, 0, -10]}],
			[0.32, {"Hips": [-18, 0, 0], "Spine": [-12, 0, 0], "Chest": [-6, 0, 0], "Head": [6, 0, 0],
				"ThighL": [55, 0, 4], "ShinL": [-75, 0, 0], "FootL": [10, 0, 0], "ThighR": [-28, 0, -4], "ShinR": [-60, 0, 0],
				"FootR": [-30, 0, 0], "UpperArmR": [60, 0, -10], "ForearmR": [90, 0, 0], "UpperArmL": [-45, 0, 10],
				"ForearmL": [80, 0, 0], "hips": [0, 0.02, -0.6]}],
			[0.52, {"ThighR": [55, 0, -4], "ShinR": [-80, 0, 0], "FootR": [10, 0, 0], "ThighL": [-28, 0, 4], "ShinL": [-65, 0, 0],
				"FootL": [-30, 0, 0], "UpperArmL": [60, 0, 10], "ForearmL": [90, 0, 0], "UpperArmR": [-45, 0, -10],
				"ForearmR": [80, 0, 0], "hips": [0, 0.02, -1.3]}],
			[0.75, {"Hips": [-14, 0, 0], "Spine": [-10, 0, 0], "ThighL": [40, 0, 4], "ShinL": [-70, 0, 0], "FootL": [10, 0, 0],
				"ThighR": [-15, 0, -4], "ShinR": [-55, 0, 0], "FootR": [-20, 0, 0], "UpperArmR": [45, 0, -10],
				"UpperArmL": [-30, 0, 10], "hips": [0, 0, -2.0]}],
		]},
		"lambreta": {"cat": "drible", "dur": 1.0, "contact": [0.3, 0.5], "cbones": ["FootL", "FootR"], "look": 0.2, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.15, {"ThighR": [22, 0, -4], "ShinR": [-22, 0, 0], "FootR": [5, 0, 0], "ThighL": [-15, 0, 4], "ShinL": [-35, 0, 0],
				"FootL": [-25, 0, 0], "Hips": [-12, 0, 0]}],
			[0.3, {"ThighL": [8, 0, 0], "ShinL": [-45, 0, 0], "FootL": [-35, 0, 0], "Hips": [-16, 0, 0], "Spine": [-10, 0, 0],
				"UpperArmL": [5, 0, -25], "UpperArmR": [5, 0, 25]}],
			[0.5, {"_e": "snap", "Hips": [-20, 0, 0], "Spine": [-12, 0, 0], "Head": [-4, 0, 0], "ThighR": [-22, 0, 0],
				"ShinR": [-120, 0, 0], "FootR": [-30, 0, 0], "ThighL": [25, 0, 4], "ShinL": [-35, 0, 0], "FootL": [10, 0, 0],
				"UpperArmL": [10, 0, -40], "UpperArmR": [10, 0, 40], "hips": [0, 0.05, 0]}],
			[0.68, {"Hips": [-10, 0, 0], "Spine": [-4, 0, 0], "Head": [8, 0, 0], "ThighR": [20, 0, -4], "ShinR": [-35, 0, 0],
				"FootR": [5, 0, 0], "ThighL": [-10, 0, 4], "ShinL": [-40, 0, 0], "hips": [0, 0, -0.15]}],
			[0.85, {"ThighL": [35, 0, 4], "ShinL": [-50, 0, 0], "ThighR": [-10, 0, -4], "ShinR": [-35, 0, 0],
				"hips": [0, 0, -0.35]}],
			[1.0, _d({"hips": [0, 0, -0.45]})],
		]},
		"finta_corpo": {"cat": "drible", "dur": 0.8, "contact": [0.55], "cbones": ["FootR"], "look": 0.3, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.22, {"Hips": [-8, 8, 12], "Spine": [-6, 6, 10], "Chest": [-3, 4, 8], "Head": [-10, 18, -6],
				"ThighL": [15, 0, -18], "ShinL": [-38, 0, 0], "FootL": [10, 0, 8], "ThighR": [14, 0, 6], "ShinR": [-30, 0, 0],
				"UpperArmL": [5, 0, -20], "UpperArmR": [5, 0, 5], "hips": [-0.13, -0.02, 0]}],
			[0.55, {"_e": "snap", "Hips": [-10, -6, -12], "Spine": [-6, -4, -10], "Chest": [-3, -4, -6], "Head": [-12, -10, 6],
				"ThighR": [25, 10, 12], "ShinR": [-30, 0, 0], "FootR": [0, 20, 0], "ThighL": [18, 0, 8], "ShinL": [-35, 0, 0],
				"FootL": [10, 0, -4], "UpperArmL": [5, 0, 0], "UpperArmR": [5, 0, 20], "hips": [0.08, 0, 0]}],
			[0.8, _d({"hips": [0.3, 0, -0.1]})],
		]},
		"puxada": {"cat": "drible", "dur": 0.7, "contact": [0.26], "cbones": ["FootR"], "look": 0.4, "keys": [
			[0.0, _d({"hips": [0, 0, 0]})],
			[0.12, {"Hips": [-6, 0, 0], "ThighR": [38, 0, -2], "ShinR": [-55, 0, 0], "FootR": [20, 0, 0]}],
			[0.26, {"_e": "out", "Hips": [-2, 0, 0], "Spine": [-2, 0, 0], "ThighR": [5, 0, -2], "ShinR": [-60, 0, 0],
				"FootR": [10, 0, 0], "hips": [0, 0, 0.1]}],
			[0.45, {"ThighL": [-10, 0, 4], "ShinL": [-30, 0, 0], "ThighR": [15, 0, -4], "ShinR": [-35, 0, 0], "FootR": [5, 0, 0],
				"hips": [0, 0, 0.3]}],
			[0.7, _d({"hips": [0, 0, 0.4]})],
		]},
	}
