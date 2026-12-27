extends RefCounted
## Hand-traced landmarks from the supplied 30 fps film. See credits/RockyVideo.md.
## Screen Y points down. Only differences within a frame are used, so camera
## motion never translates a fighter. A key is [source frame, point, ...].
const FPS := 30.0
const RISE_TIME := 2.8

# Right animal, 320x180. Hip, shoulder, wrist, two hock clearances above
# their standing positions (in pixels, with the ground tracked per frame).
const RISE = [
	[2358, Vector2(244,78), Vector2(214,55), Vector2(209,94), Vector2(0,0)],
	[2364, Vector2(244,78), Vector2(215,55), Vector2(210,95), Vector2(0,0)],
	[2370, Vector2(244,79), Vector2(216,55), Vector2(215,96), Vector2(0,0)],
	[2376, Vector2(241,76), Vector2(215,50), Vector2(212,89), Vector2(0,0)],
	[2382, Vector2(234,71), Vector2(211,37), Vector2(207,72), Vector2(0,1)],
	[2388, Vector2(231,66), Vector2(215,22), Vector2(202,60), Vector2(0,5)],
	[2394, Vector2(234,67), Vector2(218,23), Vector2(208,57), Vector2(0,8)],
	[2400, Vector2(241,73), Vector2(224,29), Vector2(217,67), Vector2(0,2)],
	[2406, Vector2(242,71), Vector2(227,26), Vector2(221,62), Vector2(5,2)],
	[2412, Vector2(236,76), Vector2(221,29), Vector2(216,62), Vector2(0,1)],
	[2418, Vector2(226,78), Vector2(211,31), Vector2(205,65), Vector2(0,0)],
	[2421, Vector2(222,74), Vector2(208,26), Vector2(199,59), Vector2(3,3)],
	[2424, Vector2(222,69), Vector2(208,21), Vector2(197,52), Vector2(7,9)],
	[2427, Vector2(221,71), Vector2(208,22), Vector2(196,54), Vector2(5,6)],
	[2430, Vector2(218,80), Vector2(208,30), Vector2(196,58), Vector2(0,0)],
	[2436, Vector2(221,78), Vector2(211,28), Vector2(202,58), Vector2(0,1)],
	[2442, Vector2(234,80), Vector2(221,30), Vector2(210,60), Vector2(0,1)]
]

# Left animal, 480x270. Hip, shoulder, near and far wrists, base of ears.
# It reaches with the far paw first, then turns its head as the paws cross.
const ENTRY = [
	[2724, Vector2(184,123), Vector2(209,72), Vector2(201,124), Vector2(222,126), Vector2(207,43)],
	[2726, Vector2(190,109), Vector2(217,59), Vector2(210,108), Vector2(230,110), Vector2(215,29)],
	[2728, Vector2(199,100), Vector2(224,51), Vector2(222,99), Vector2(241,97), Vector2(223,18)],
	[2730, Vector2(202,102), Vector2(228,50), Vector2(238,91), Vector2(254,85), Vector2(225,20)],
	[2732, Vector2(208,104), Vector2(234,51), Vector2(256,82), Vector2(264,69), Vector2(225,22)],
	[2734, Vector2(207,111), Vector2(238,57), Vector2(266,71), Vector2(267,41), Vector2(221,34)],
	[2736, Vector2(207,121), Vector2(240,63), Vector2(266,50), Vector2(276,38), Vector2(220,44)],
	[2738, Vector2(211,120), Vector2(242,59), Vector2(267,32), Vector2(278,48), Vector2(220,46)],
	[2740, Vector2(213,122), Vector2(243,55), Vector2(271,33), Vector2(275,56), Vector2(218,52)],
	[2742, Vector2(211,124), Vector2(244,55), Vector2(267,64), Vector2(280,36), Vector2(217,51)],
	[2745, Vector2(209,111), Vector2(240,42), Vector2(274,50), Vector2(277,34), Vector2(218,32)],
	[2748, Vector2(204,97), Vector2(239,28), Vector2(270,33), Vector2(267,18), Vector2(216,18)]
]

# Right animal, 480x270. Hip, shoulder and both hocks. The far foot comes
# down while the near foot still pushes. Occluded points are estimates.
const KICK = [
	[2816, Vector2(267,106), Vector2(244,41), Vector2(272,156), Vector2(277,156)],
	[2819, Vector2(258,111), Vector2(236,44), Vector2(261,149), Vector2(267,147)],
	[2821, Vector2(248,105), Vector2(226,45), Vector2(232,137), Vector2(237,139)],
	[2822, Vector2(243,106), Vector2(226,46), Vector2(207,130), Vector2(213,131)],
	[2823, Vector2(239,110), Vector2(224,51), Vector2(195,114), Vector2(198,117)],
	[2825, Vector2(231,115), Vector2(222,54), Vector2(178,124), Vector2(181,124)],
	[2827, Vector2(226,118), Vector2(222,55), Vector2(169,127), Vector2(175,129)],
	[2829, Vector2(224,121), Vector2(224,59), Vector2(165,129), Vector2(190,141)],
	[2831, Vector2(223,125), Vector2(228,63), Vector2(164,132), Vector2(207,174)],
	[2833, Vector2(227,135), Vector2(233,70), Vector2(183,149), Vector2(222,193)],
	[2834, Vector2(230,141), Vector2(237,77), Vector2(196,172), Vector2(233,196)],
	[2835, Vector2(233,145), Vector2(240,80), Vector2(217,189), Vector2(240,198)],
	[2837, Vector2(238,147), Vector2(242,81), Vector2(231,197), Vector2(247,195)],
	[2840, Vector2(243,144), Vector2(237,81), Vector2(236,195), Vector2(250,193)]
]

# Right animal, 480x270. Hip, hock and toe in the second, much faster push.
# The two feet overlap in profile. Use the same silhouette on both legs.
const PUSH = [
	[4480, Vector2(232,86), Vector2(237,160), Vector2(235,178)],
	[4482, Vector2(221,84), Vector2(223,160), Vector2(220,177)],
	[4484, Vector2(220,101), Vector2(212,171), Vector2(207,190)],
	[4486, Vector2(229,91), Vector2(222,170), Vector2(220,191)],
	[4487, Vector2(238,76), Vector2(211,120), Vector2(190,86)],
	[4488, Vector2(250,61), Vector2(202,86), Vector2(198,50)],
	[4489, Vector2(256,62), Vector2(198,61), Vector2(190,38)],
	[4490, Vector2(257,61), Vector2(191,40), Vector2(182,29)],
	[4491, Vector2(252,53), Vector2(183,37), Vector2(174,30)],
	[4492, Vector2(244,42), Vector2(177,39), Vector2(165,42)],
	[4493, Vector2(247,43), Vector2(194,46), Vector2(173,36)],
	[4494, Vector2(263,55), Vector2(214,72), Vector2(193,55)],
	[4495, Vector2(270,69), Vector2(231,96), Vector2(210,79)],
	[4496, Vector2(279,79), Vector2(249,119), Vector2(229,101)],
	[4497, Vector2(286,82), Vector2(268,137), Vector2(244,126)],
	[4498, Vector2(295,82), Vector2(280,149), Vector2(257,144)],
	[4500, Vector2(315,108), Vector2(330,177), Vector2(325,194)]
]

# Locate the two bracketing film frames once, then interpolate all points.
static func sample(keys: Array, frame: float) -> Array:
	var j := 1
	while j < keys.size() - 1 and keys[j][0] < frame:
		j += 1
	var a: Array = keys[j-1]
	var b: Array = keys[j]
	var u := clampf(inverse_lerp(a[0], b[0], frame), 0.0, 1.0)
	var row := []
	for i in range(1, a.size()):
		row.append(a[i].lerp(b[i], u))
	return row

static func entry(t: float) -> Array:
	return sample(ENTRY, 2724.0 + (t - 0.34) * FPS)

static func kick(t: float, length: float) -> Array:
	# The first check for damage is always at 0.50 s.
	var f := lerpf(2816.0, 2825.0, t / 0.5) if t <= 0.5 else lerpf(2825.0, 2840.0, (t - 0.5) / (length - 0.5))
	return sample(KICK, f)

static func push(t: float) -> Vector3:
	# Keep the hocks on the opponent throughout the existing paired contact.
	var f := remap(t, 1.90, 2.19, 4480.0, 4490.0)
	if t > 2.19:
		f = remap(t, 2.19, 2.33, 4490.0, 4492.0) if t <= 2.33 else remap(t, 2.33, 2.66, 4492.0, 4500.0)
	var row := sample(PUSH, f)
	var heel: Vector2 = row[1] - row[0]
	var toe: Vector2 = row[2] - row[1]
	var reach := clampf(-heel.x / 66.0, 0.0, 1.0)
	var lift := clampf((74.0 - heel.y) / 81.0, 0.0, 1.0)
	var turn := smoothstep(-12.0, 24.0, -toe.y)
	return Vector3(lerpf(0.115, -0.75, reach), 0.169 + lift * 0.715, -lift * (0.85 + 0.40 * turn))
