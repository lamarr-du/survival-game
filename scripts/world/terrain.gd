extends RefCounted
## 固定地貌与徒步路线。二维坐标沿用世界 X/Z，木屋正门朝北（-Z）。
const FORK := Vector2(0, -24)
const LOOKOUT := Vector2(0, -86)
const SADDLE := Vector2(9, -118)
const TRAIL := [Vector2(0, -2), Vector2(-0.4, -7), Vector2(1, -13), Vector2(-1, -19), FORK]
const CLIMB := [
	FORK, Vector2(-8, -31), Vector2(-22, -34), Vector2(-31, -42),
	Vector2(-33, -49), Vector2(-27, -53), Vector2(-9, -54), Vector2(-5, -57),
	Vector2(-9, -61), Vector2(-25, -66), Vector2(-28, -70), Vector2(-24, -75),
	Vector2(-9, -78), LOOKOUT, Vector2(4, -96), Vector2(1, -104), SADDLE,
]
const VALLEY := [
	FORK, Vector2(10, -30), Vector2(22, -41), Vector2(37, -46),
	Vector2(46, -58), Vector2(50, -76), Vector2(56, -90), Vector2(52, -108),
	Vector2(43, -121), Vector2(29, -131), Vector2(13, -134),
	Vector2(8, -131), Vector2(18, -123), Vector2(17, -120), SADDLE,
]
const NORTH_LINK := [Vector2(13, -134), Vector2(7, -156), Vector2(5.4, -184), Vector2(2.7, -188), Vector2(0, -192)]
const WEST_LINK := [Vector2(-83, 0), Vector2(-132, 3), Vector2(-184, -3.9), Vector2(-188, -2.0), Vector2(-192, 0)]
const EAST_LINK := [Vector2(10, -30), Vector2(28, -16), Vector2(48, -2), Vector2(96, 4), Vector2(146, -2), Vector2(184, -3.9), Vector2(188, -2.0), Vector2(192, 0)]
const SOUTHEAST_LINK := [Vector2(48, -2), Vector2(72, 42), Vector2(96, 88), Vector2(106, 140), Vector2(112.3, 184), Vector2(116.1, 188), Vector2(119.8, 192)]
const SOUTH_BRIDGE_LINK := [Vector2(-81, 17), Vector2(-50, 17), Vector2(-32, 9), Vector2(-19, -4)]

# 岩柱位置、半径与露出地面的高度。双峰为门前地标，背坡石林标出谷口。
const CRAGS := [
	Vector4(-12, -95, 4.1, 13), Vector4(-21, -91, 3.3, 13),
	Vector4(-8, -101, 2.6, 6), Vector4(68, -83, 5, 11),
	Vector4(71, -91, 4, 7), Vector4(36, -151, 5, 15),
	Vector4(41, -156, 4, 9), Vector4(29, -154, 3, 6),
	Vector4(-99, -54, 6, 11), Vector4(72, 91, 6, 8),
]


static func clear_of_crags(p: Vector2) -> bool:
	for rock: Vector4 in CRAGS:
		if p.distance_to(Vector2(rock.x, rock.y)) < rock.z + 2.5:
			return false
	return true


static func _hill(x: float, z: float, rx: float, rz: float, h: float) -> float:
	var d := Vector2(x / rx, z / rz).length()
	return h * (1.0 - smoothstep(0.08, 1.0, d))


static func height(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var knolls := 0.6 * sin(x * 0.28 + z * 0.17) + 0.46 * cos(z * 0.31 - x * 0.12) + 0.27 * sin(x * 0.47 - z * 0.35)
	var near := smoothstep(8.0, 25.0, d) * (knolls + 0.85)
	if d <= 30:
		return near
	# 北脊和东坡之间留出弯曲的低谷。峰顶向南伸出一小段平肩供回望。
	var u := x + 3.5 * sin(z * 0.074)
	var v := z + 3.0 * sin(x * 0.086)
	var ridge := _hill(u, v + 98, 56, 67, 27)
	ridge = maxf(ridge, _hill(u + 44, v + 106, 59, 54, 21))
	ridge = maxf(ridge, _hill(u - 106, v + 89, 55, 80, 23))
	ridge = maxf(ridge, _hill(u + 116, v + 37, 72, 51, 17))
	ridge = maxf(ridge, _hill(u - 114, v - 38, 59, 61, 13))
	ridge = maxf(ridge, _hill(u - 52, v - 112, 83, 53, 18))
	ridge = maxf(ridge, _hill(u + 70, v - 95, 61, 72, 16))
	ridge = maxf(ridge, _hill(u + 135, v - 133, 60, 53, 19))
	# 山背低地低于屋基，边缘重新抬高，确保岩壁脚下平整。
	var basin := _hill(x - 7, z + 158, 65, 34, 10)
	var rolling := 1.4 * sin(x * 0.079 + z * 0.031) + 1.1 * cos(z * 0.102)
	var rim := smoothstep(157, 194, maxf(absf(x), absf(z))) * (7.0 + 3.0 * sin(u * 0.17 + v * 0.12))
	var outer := 3.1 + rim + ridge - basin + rolling * 0.7 + knolls * 0.24
	return lerpf(near, outer, smoothstep(30.0, 50.0, d))
