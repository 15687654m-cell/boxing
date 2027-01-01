extends RefCounted
## Local-space FK from the four recorded arm tracks of each source clip.
## Timing markers are frame numbers in the uncut BVH and GLB files.
const Reference=preload("res://src/animation/reference_motion.gd")
const BANK=preload("res://assets/BoxingArms.res")
const MARK={
	"DuckLeft":35,"DuckRight":22,
	"JabLeft":34,"JabRight":24,"CrossLeft":24,"CrossRight":21,
	"HookLeft":28,"HookRight":33,"UppercutLeft":30,"UppercutRight":20,
	"BodyJabLeft":21,"BodyJabRight":24,"BodyHookLeft":34,"BodyHookRight":19,
	"BlockLeftHigh":29,"BlockRightHigh":24,"BlockMiddleHigh":27,"BlockRightMiddle":27,"BlockLeftMiddle":27,
	"BlockLeftLow":24,"BlockRightLow":32,"DodgeLeft":19,"DodgeRight":25,
	"Punch_cross_right_2":8,"Punch_jab_left_2":5
}
var used=[{},{}]
## Shiho's punches from the video capture, 30 frames a second:
## upper arm and forearm of the punching arm.
const VIDEO_JAB=[
	[Vector3(0.422,-0.906,0.016),Vector3(0.740,0.605,0.292)],
	[Vector3(0.436,-0.900,0.032),Vector3(0.734,0.605,0.309)],
	[Vector3(0.448,-0.893,0.037),Vector3(0.733,0.603,0.316)],
	[Vector3(0.461,-0.887,0.037),Vector3(0.736,0.597,0.319)],
	[Vector3(0.478,-0.877,0.036),Vector3(0.745,0.585,0.320)],
	[Vector3(0.507,-0.862,0.030),Vector3(0.762,0.567,0.314)],
	[Vector3(0.552,-0.834,0.025),Vector3(0.782,0.542,0.308)],
	[Vector3(0.616,-0.787,0.026),Vector3(0.802,0.509,0.313)],
	[Vector3(0.698,-0.715,0.034),Vector3(0.821,0.468,0.326)],
	[Vector3(0.788,-0.615,0.037),Vector3(0.845,0.423,0.327)],
	[Vector3(0.870,-0.492,0.013),Vector3(0.879,0.379,0.289)],
	[Vector3(0.929,-0.367,-0.042),Vector3(0.916,0.340,0.213)],
	[Vector3(0.956,-0.277,-0.095),Vector3(0.939,0.315,0.139)],
	[Vector3(0.961,-0.251,-0.116),Vector3(0.945,0.306,0.113)],
	[Vector3(0.957,-0.266,-0.115),Vector3(0.945,0.306,0.114)],
	[Vector3(0.938,-0.334,-0.090),Vector3(0.940,0.313,0.137)],
	[Vector3(0.888,-0.458,-0.040),Vector3(0.922,0.337,0.191)],
	[Vector3(0.799,-0.601,-0.006),Vector3(0.899,0.378,0.222)],
	[Vector3(0.691,-0.723,-0.003),Vector3(0.882,0.425,0.205)],
	[Vector3(0.587,-0.809,-0.007),Vector3(0.865,0.472,0.169)],
	[Vector3(0.508,-0.861,-0.003),Vector3(0.844,0.513,0.156)],
	[Vector3(0.463,-0.886,0.007),Vector3(0.818,0.547,0.176)],
	[Vector3(0.448,-0.894,0.016),Vector3(0.790,0.573,0.216)],
	[Vector3(0.447,-0.894,0.023),Vector3(0.764,0.593,0.255)],
	[Vector3(0.450,-0.893,0.028),Vector3(0.742,0.606,0.288)],
	[Vector3(0.460,-0.888,0.033),Vector3(0.727,0.613,0.308)],
	[Vector3(0.470,-0.882,0.035),Vector3(0.723,0.615,0.315)],
	[Vector3(0.479,-0.877,0.034),Vector3(0.725,0.612,0.316)],
	[Vector3(0.489,-0.872,0.030),Vector3(0.735,0.602,0.310)]
]
const VIDEO_CROSS=[
	[Vector3(0.423,-0.865,0.269),Vector3(0.870,0.492,0.037)],
	[Vector3(0.416,-0.869,0.267),Vector3(0.876,0.481,0.045)],
	[Vector3(0.394,-0.880,0.266),Vector3(0.888,0.457,0.046)],
	[Vector3(0.355,-0.896,0.266),Vector3(0.908,0.416,0.039)],
	[Vector3(0.308,-0.912,0.272),Vector3(0.934,0.358,0.014)],
	[Vector3(0.265,-0.919,0.292),Vector3(0.959,0.281,-0.025)],
	[Vector3(0.235,-0.915,0.328),Vector3(0.980,0.189,-0.065)],
	[Vector3(0.222,-0.900,0.374),Vector3(0.991,0.090,-0.102)],
	[Vector3(0.245,-0.866,0.436),Vector3(0.994,-0.003,-0.109)],
	[Vector3(0.314,-0.793,0.521),Vector3(0.992,-0.071,-0.107)],
	[Vector3(0.437,-0.679,0.590),Vector3(0.986,-0.100,-0.134)],
	[Vector3(0.598,-0.539,0.593),Vector3(0.976,-0.105,-0.191)],
	[Vector3(0.757,-0.401,0.515),Vector3(0.953,-0.096,-0.288)],
	[Vector3(0.861,-0.304,0.407),Vector3(0.914,-0.072,-0.400)],
	[Vector3(0.897,-0.275,0.347),Vector3(0.869,-0.047,-0.492)],
	[Vector3(0.900,-0.292,0.322),Vector3(0.831,-0.024,-0.556)],
	[Vector3(0.878,-0.361,0.316),Vector3(0.806,0.010,-0.592)],
	[Vector3(0.825,-0.475,0.307),Vector3(0.762,0.069,-0.644)],
	[Vector3(0.754,-0.599,0.270),Vector3(0.698,0.154,-0.699)],
	[Vector3(0.668,-0.705,0.238),Vector3(0.655,0.248,-0.714)],
	[Vector3(0.576,-0.779,0.247),Vector3(0.674,0.330,-0.661)],
	[Vector3(0.489,-0.824,0.285),Vector3(0.741,0.390,-0.547)],
	[Vector3(0.424,-0.849,0.316),Vector3(0.804,0.429,-0.413)],
	[Vector3(0.394,-0.860,0.325),Vector3(0.841,0.452,-0.299)],
	[Vector3(0.387,-0.863,0.325),Vector3(0.860,0.464,-0.214)],
	[Vector3(0.391,-0.862,0.322),Vector3(0.870,0.469,-0.153)],
	[Vector3(0.406,-0.858,0.313),Vector3(0.876,0.471,-0.106)],
	[Vector3(0.424,-0.853,0.304),Vector3(0.880,0.471,-0.067)],
	[Vector3(0.436,-0.851,0.293),Vector3(0.882,0.470,-0.041)]
]
const VIDEO_BODY=[
	[Vector3(0.473,-0.880,-0.046),Vector3(0.813,0.532,0.236)],
	[Vector3(0.475,-0.880,-0.019),Vector3(0.813,0.545,0.203)],
	[Vector3(0.468,-0.884,-0.011),Vector3(0.824,0.542,0.166)],
	[Vector3(0.443,-0.896,-0.013),Vector3(0.849,0.513,0.124)],
	[Vector3(0.401,-0.915,-0.028),Vector3(0.889,0.451,0.079)],
	[Vector3(0.349,-0.934,-0.068),Vector3(0.933,0.359,0.039)],
	[Vector3(0.299,-0.945,-0.133),Vector3(0.971,0.239,0.025)],
	[Vector3(0.281,-0.935,-0.217),Vector3(0.992,0.099,0.076)],
	[Vector3(0.336,-0.890,-0.307),Vector3(0.984,-0.030,0.173)],
	[Vector3(0.466,-0.806,-0.365),Vector3(0.961,-0.117,0.251)],
	[Vector3(0.607,-0.697,-0.382),Vector3(0.951,-0.154,0.269)],
	[Vector3(0.697,-0.598,-0.396),Vector3(0.951,-0.161,0.263)],
	[Vector3(0.746,-0.543,-0.385),Vector3(0.950,-0.160,0.268)],
	[Vector3(0.786,-0.530,-0.318),Vector3(0.938,-0.154,0.312)],
	[Vector3(0.812,-0.544,-0.211),Vector3(0.887,-0.139,0.439)],
	[Vector3(0.794,-0.600,-0.099),Vector3(0.797,-0.101,0.595)],
	[Vector3(0.738,-0.674,-0.033),Vector3(0.725,-0.024,0.689)],
	[Vector3(0.669,-0.743,-0.033),Vector3(0.726,0.087,0.682)],
	[Vector3(0.605,-0.794,-0.063),Vector3(0.782,0.211,0.587)],
	[Vector3(0.556,-0.828,-0.081),Vector3(0.832,0.326,0.450)],
	[Vector3(0.526,-0.847,-0.081),Vector3(0.849,0.420,0.320)],
	[Vector3(0.512,-0.857,-0.066),Vector3(0.841,0.489,0.232)],
	[Vector3(0.506,-0.861,-0.047),Vector3(0.825,0.536,0.180)],
	[Vector3(0.501,-0.865,-0.030),Vector3(0.814,0.563,0.145)],
	[Vector3(0.492,-0.870,-0.022),Vector3(0.812,0.571,0.117)],
	[Vector3(0.477,-0.879,-0.021),Vector3(0.818,0.568,0.090)],
	[Vector3(0.453,-0.891,-0.028),Vector3(0.836,0.545,0.059)],
	[Vector3(0.420,-0.906,-0.055),Vector3(0.870,0.492,0.022)],
	[Vector3(0.382,-0.919,-0.099),Vector3(0.913,0.408,-0.004)]
]
## Game clip name: [arm, frames]. The full punch is at frame 13.
const VIDEO={
	"JabLeft":[1,VIDEO_JAB],"Punch_jab_left_2":[1,VIDEO_JAB],
	"CrossRight":[0,VIDEO_CROSS],"Punch_cross_right_2":[0,VIDEO_CROSS],
	"BodyJabLeft":[1,VIDEO_BODY]
}
## Shiho's stance from the video capture, 10 samples a second. Each row is
## right upper arm, right forearm, left upper arm, left forearm.
const STANCE=[
	[Vector3(0.096,-0.945,0.314),Vector3(0.666,0.736,-0.120),Vector3(0.042,-0.993,-0.111),Vector3(0.564,0.668,0.486)],
	[Vector3(0.089,-0.947,0.309),Vector3(0.673,0.730,-0.117),Vector3(0.039,-0.993,-0.113),Vector3(0.570,0.664,0.484)],
	[Vector3(0.085,-0.950,0.301),Vector3(0.687,0.718,-0.112),Vector3(0.032,-0.993,-0.112),Vector3(0.582,0.660,0.475)],
	[Vector3(0.091,-0.953,0.290),Vector3(0.703,0.703,-0.106),Vector3(0.022,-0.994,-0.107),Vector3(0.597,0.658,0.460)],
	[Vector3(0.107,-0.956,0.274),Vector3(0.717,0.690,-0.099),Vector3(0.011,-0.995,-0.098),Vector3(0.613,0.656,0.440)],
	[Vector3(0.124,-0.958,0.258),Vector3(0.726,0.681,-0.090),Vector3(-0.000,-0.996,-0.088),Vector3(0.628,0.655,0.419)],
	[Vector3(0.130,-0.961,0.244),Vector3(0.732,0.677,-0.083),Vector3(-0.008,-0.997,-0.080),Vector3(0.640,0.653,0.404)],
	[Vector3(0.111,-0.965,0.238),Vector3(0.736,0.673,-0.078),Vector3(-0.011,-0.997,-0.078),Vector3(0.648,0.649,0.399)],
	[Vector3(0.065,-0.968,0.242),Vector3(0.741,0.667,-0.077),Vector3(-0.007,-0.996,-0.084),Vector3(0.652,0.641,0.405)],
	[Vector3(0.004,-0.967,0.255),Vector3(0.750,0.657,-0.080),Vector3(0.004,-0.995,-0.097),Vector3(0.653,0.630,0.420)],
	[Vector3(-0.050,-0.961,0.273),Vector3(0.759,0.646,-0.088),Vector3(0.017,-0.993,-0.113),Vector3(0.653,0.617,0.440)],
	[Vector3(-0.081,-0.953,0.293),Vector3(0.765,0.637,-0.097),Vector3(0.028,-0.991,-0.128),Vector3(0.652,0.605,0.457)],
	[Vector3(-0.082,-0.947,0.310),Vector3(0.767,0.633,-0.106),Vector3(0.035,-0.990,-0.139),Vector3(0.649,0.599,0.469)],
	[Vector3(-0.060,-0.945,0.323),Vector3(0.764,0.635,-0.113),Vector3(0.035,-0.989,-0.143),Vector3(0.645,0.600,0.473)],
	[Vector3(-0.025,-0.944,0.328),Vector3(0.758,0.642,-0.117),Vector3(0.030,-0.990,-0.140),Vector3(0.638,0.610,0.470)],
	[Vector3(0.015,-0.945,0.327),Vector3(0.748,0.654,-0.116),Vector3(0.021,-0.991,-0.131),Vector3(0.630,0.623,0.462)],
	[Vector3(0.055,-0.946,0.318),Vector3(0.736,0.668,-0.112),Vector3(0.012,-0.993,-0.118),Vector3(0.623,0.639,0.451)],
	[Vector3(0.089,-0.948,0.304),Vector3(0.724,0.682,-0.106),Vector3(0.005,-0.995,-0.104),Vector3(0.618,0.653,0.438)],
	[Vector3(0.117,-0.951,0.287),Vector3(0.713,0.695,-0.098),Vector3(0.003,-0.996,-0.090),Vector3(0.617,0.663,0.424)],
	[Vector3(0.135,-0.954,0.269),Vector3(0.704,0.704,-0.090),Vector3(0.005,-0.997,-0.080),Vector3(0.619,0.668,0.413)],
	[Vector3(0.142,-0.956,0.255),Vector3(0.699,0.710,-0.082),Vector3(0.010,-0.997,-0.074),Vector3(0.625,0.667,0.406)],
	[Vector3(0.137,-0.959,0.248),Vector3(0.698,0.712,-0.077),Vector3(0.017,-0.997,-0.074),Vector3(0.632,0.660,0.406)],
	[Vector3(0.122,-0.961,0.248),Vector3(0.702,0.708,-0.074),Vector3(0.024,-0.996,-0.081),Vector3(0.638,0.649,0.413)],
	[Vector3(0.099,-0.962,0.256),Vector3(0.711,0.699,-0.076),Vector3(0.030,-0.995,-0.093),Vector3(0.643,0.636,0.428)],
	[Vector3(0.074,-0.961,0.268),Vector3(0.723,0.686,-0.080),Vector3(0.034,-0.994,-0.108),Vector3(0.644,0.621,0.446)],
	[Vector3(0.053,-0.958,0.282),Vector3(0.736,0.671,-0.087),Vector3(0.035,-0.992,-0.122),Vector3(0.643,0.610,0.464)],
	[Vector3(0.040,-0.955,0.295),Vector3(0.748,0.657,-0.094),Vector3(0.034,-0.991,-0.132),Vector3(0.638,0.604,0.477)],
	[Vector3(0.035,-0.952,0.303),Vector3(0.758,0.645,-0.100),Vector3(0.030,-0.990,-0.137),Vector3(0.630,0.606,0.485)],
	[Vector3(0.037,-0.951,0.306),Vector3(0.764,0.637,-0.104),Vector3(0.025,-0.990,-0.137),Vector3(0.618,0.616,0.488)],
	[Vector3(0.042,-0.952,0.305),Vector3(0.767,0.633,-0.106),Vector3(0.021,-0.991,-0.131),Vector3(0.606,0.631,0.485)],
	[Vector3(0.049,-0.953,0.297),Vector3(0.768,0.631,-0.106),Vector3(0.018,-0.992,-0.121),Vector3(0.595,0.647,0.477)],
	[Vector3(0.056,-0.957,0.286),Vector3(0.768,0.633,-0.103),Vector3(0.016,-0.994,-0.110),Vector3(0.590,0.661,0.465)],
	[Vector3(0.062,-0.961,0.271),Vector3(0.764,0.638,-0.096),Vector3(0.014,-0.995,-0.097),Vector3(0.590,0.670,0.450)],
	[Vector3(0.067,-0.965,0.255),Vector3(0.756,0.648,-0.087),Vector3(0.012,-0.996,-0.084),Vector3(0.598,0.674,0.434)],
	[Vector3(0.067,-0.968,0.242),Vector3(0.745,0.662,-0.076),Vector3(0.009,-0.997,-0.074),Vector3(0.609,0.672,0.421)],
	[Vector3(0.059,-0.970,0.236),Vector3(0.734,0.676,-0.067),Vector3(0.007,-0.998,-0.069),Vector3(0.621,0.666,0.414)],
	[Vector3(0.041,-0.971,0.237),Vector3(0.725,0.686,-0.060),Vector3(0.007,-0.997,-0.072),Vector3(0.628,0.657,0.417)],
	[Vector3(0.015,-0.969,0.248),Vector3(0.724,0.687,-0.060),Vector3(0.011,-0.996,-0.083),Vector3(0.630,0.647,0.431)],
	[Vector3(-0.013,-0.964,0.264),Vector3(0.731,0.679,-0.065),Vector3(0.018,-0.995,-0.100),Vector3(0.629,0.634,0.450)],
	[Vector3(-0.036,-0.959,0.282),Vector3(0.743,0.665,-0.074),Vector3(0.029,-0.993,-0.118),Vector3(0.628,0.621,0.470)],
	[Vector3(-0.045,-0.953,0.300),Vector3(0.756,0.648,-0.086),Vector3(0.039,-0.990,-0.136),Vector3(0.629,0.608,0.484)],
	[Vector3(-0.038,-0.949,0.313),Vector3(0.766,0.635,-0.097),Vector3(0.046,-0.988,-0.148),Vector3(0.632,0.600,0.490)],
	[Vector3(-0.017,-0.947,0.320),Vector3(0.770,0.630,-0.106),Vector3(0.049,-0.987,-0.154),Vector3(0.635,0.598,0.489)],
	[Vector3(0.012,-0.947,0.321),Vector3(0.767,0.632,-0.112),Vector3(0.046,-0.987,-0.153),Vector3(0.637,0.602,0.481)],
	[Vector3(0.044,-0.948,0.315),Vector3(0.759,0.641,-0.113),Vector3(0.040,-0.988,-0.147),Vector3(0.636,0.612,0.471)],
	[Vector3(0.073,-0.950,0.304),Vector3(0.748,0.654,-0.112),Vector3(0.032,-0.990,-0.138),Vector3(0.631,0.625,0.459)],
	[Vector3(0.097,-0.952,0.290),Vector3(0.737,0.667,-0.109),Vector3(0.024,-0.992,-0.126),Vector3(0.623,0.641,0.448)],
	[Vector3(0.114,-0.955,0.275),Vector3(0.727,0.679,-0.104),Vector3(0.018,-0.993,-0.115),Vector3(0.615,0.656,0.438)],
	[Vector3(0.123,-0.958,0.260),Vector3(0.717,0.690,-0.097),Vector3(0.014,-0.994,-0.106),Vector3(0.608,0.667,0.431)],
	[Vector3(0.121,-0.961,0.249),Vector3(0.711,0.698,-0.089),Vector3(0.014,-0.995,-0.101),Vector3(0.605,0.671,0.428)],
	[Vector3(0.109,-0.963,0.245),Vector3(0.709,0.701,-0.082),Vector3(0.017,-0.995,-0.100),Vector3(0.608,0.668,0.430)],
	[Vector3(0.087,-0.965,0.247),Vector3(0.712,0.698,-0.077),Vector3(0.022,-0.994,-0.105),Vector3(0.615,0.656,0.438)],
	[Vector3(0.060,-0.965,0.255),Vector3(0.723,0.687,-0.075),Vector3(0.028,-0.993,-0.114),Vector3(0.625,0.638,0.451)],
	[Vector3(0.035,-0.963,0.268),Vector3(0.737,0.672,-0.076),Vector3(0.033,-0.992,-0.124),Vector3(0.635,0.617,0.464)],
	[Vector3(0.018,-0.959,0.282),Vector3(0.751,0.656,-0.080),Vector3(0.035,-0.990,-0.133),Vector3(0.642,0.601,0.475)],
	[Vector3(0.013,-0.955,0.295),Vector3(0.760,0.644,-0.086),Vector3(0.033,-0.990,-0.139),Vector3(0.643,0.595,0.482)],
	[Vector3(0.018,-0.952,0.306),Vector3(0.762,0.642,-0.092),Vector3(0.030,-0.990,-0.139),Vector3(0.637,0.600,0.484)],
	[Vector3(0.032,-0.949,0.312),Vector3(0.755,0.648,-0.097),Vector3(0.029,-0.990,-0.135),Vector3(0.622,0.616,0.483)],
	[Vector3(0.051,-0.948,0.314),Vector3(0.744,0.660,-0.101),Vector3(0.031,-0.991,-0.127),Vector3(0.603,0.638,0.479)],
	[Vector3(0.071,-0.948,0.310),Vector3(0.734,0.671,-0.102),Vector3(0.032,-0.992,-0.118),Vector3(0.584,0.660,0.473)],
	[Vector3(0.094,-0.949,0.300),Vector3(0.728,0.678,-0.099),Vector3(0.027,-0.994,-0.109),Vector3(0.574,0.676,0.462)],
	[Vector3(0.117,-0.952,0.284),Vector3(0.727,0.680,-0.093),Vector3(0.012,-0.995,-0.101),Vector3(0.581,0.681,0.446)],
	[Vector3(0.138,-0.954,0.265),Vector3(0.727,0.681,-0.084),Vector3(-0.008,-0.995,-0.096),Vector3(0.600,0.676,0.428)],
	[Vector3(0.148,-0.957,0.248),Vector3(0.729,0.681,-0.074),Vector3(-0.024,-0.995,-0.093),Vector3(0.624,0.664,0.413)],
	[Vector3(0.135,-0.962,0.237),Vector3(0.733,0.677,-0.066),Vector3(-0.027,-0.995,-0.094),Vector3(0.644,0.649,0.405)],
	[Vector3(0.092,-0.967,0.236),Vector3(0.743,0.667,-0.063),Vector3(-0.016,-0.995,-0.100),Vector3(0.659,0.632,0.408)],
	[Vector3(0.023,-0.969,0.246),Vector3(0.755,0.653,-0.065),Vector3(0.005,-0.994,-0.110),Vector3(0.667,0.616,0.419)],
	[Vector3(-0.050,-0.963,0.264),Vector3(0.765,0.640,-0.072),Vector3(0.029,-0.992,-0.122),Vector3(0.671,0.601,0.435)],
	[Vector3(-0.099,-0.954,0.283),Vector3(0.768,0.635,-0.081),Vector3(0.049,-0.990,-0.133),Vector3(0.671,0.589,0.451)],
	[Vector3(-0.112,-0.948,0.299),Vector3(0.765,0.638,-0.090),Vector3(0.059,-0.989,-0.139),Vector3(0.668,0.583,0.462)],
	[Vector3(-0.092,-0.947,0.309),Vector3(0.759,0.644,-0.099),Vector3(0.058,-0.989,-0.139),Vector3(0.665,0.584,0.465)],
	[Vector3(-0.053,-0.949,0.311),Vector3(0.757,0.644,-0.107),Vector3(0.046,-0.990,-0.132),Vector3(0.663,0.590,0.461)],
	[Vector3(-0.010,-0.953,0.304),Vector3(0.768,0.631,-0.112),Vector3(0.028,-0.992,-0.121),Vector3(0.662,0.599,0.451)],
	[Vector3(0.028,-0.957,0.289),Vector3(0.791,0.601,-0.116),Vector3(0.007,-0.994,-0.107),Vector3(0.664,0.606,0.438)],
	[Vector3(0.055,-0.961,0.272),Vector3(0.820,0.560,-0.120),Vector3(-0.011,-0.995,-0.095),Vector3(0.670,0.610,0.424)],
	[Vector3(0.073,-0.964,0.256),Vector3(0.846,0.518,-0.123),Vector3(-0.025,-0.996,-0.085),Vector3(0.676,0.610,0.413)],
	[Vector3(0.082,-0.966,0.245),Vector3(0.863,0.489,-0.125),Vector3(-0.033,-0.996,-0.080),Vector3(0.681,0.609,0.406)],
	[Vector3(0.085,-0.967,0.241),Vector3(0.871,0.476,-0.125),Vector3(-0.036,-0.996,-0.077),Vector3(0.684,0.608,0.404)],
	[Vector3(0.086,-0.967,0.240),Vector3(0.872,0.473,-0.125),Vector3(-0.037,-0.996,-0.077),Vector3(0.684,0.608,0.403)]
]

static func read(key:String,k:int,seconds:float,facing:float):
	var a:Animation=BANK.get_animation(key)
	var t=clampf(seconds,0.,a.length)
	var frame=Vector3(facing,1.,facing)
	return [a.position_track_interpolate(2*k,t).normalized()*frame,
			a.position_track_interpolate(2*k+1,t).normalized()*frame]

func sample_arm(d,k,key,seconds):
	used[d.id][key]=true
	return read(key,k,seconds,d.facing)

func select_clip(e,i,alternate):
	var left=e[5]>0.
	var side="Left" if left else "Right"
	if i!=e[2]:
		if e[1]=="miss":return "Dodge"+side
		if e[4]=="body":return "Block"+side+"Low"
		if alternate and e[1]=="guard":return "Block"+side+"High"
		return "BlockMiddleHigh" if e[1]=="guard" else "Block"+side+"Middle"
	match e[4]:
		"body":return ("BodyHook" if alternate else "BodyJab")+side
		"hook":return "Hook"+side
		"up":return "Uppercut"+side
		"cross":return "Punch_cross_right_2" if alternate and not left else "Cross"+side
		_:return "Punch_jab_left_2" if alternate and left else "Jab"+side

func video(d,k,key,dt):
	var clip=VIDEO[key]
	# The other hand stays in the stance.
	if k!=clip[0]:return stance(d,k,0.)
	used[d.id][key]=true
	var frames=clip[1]
	var u=clampf(13.+dt*1.12*30.,0.,float(frames.size()-1))
	var i=mini(int(u),frames.size()-2)
	var w=u-i
	var mirror=Vector3(d.facing,1.,d.facing)
	var pair=[]
	for n in 2:
		pair.append(frames[i][n].lerp(frames[i+1][n],w).normalized()*mirror)
	return pair

func around(d,k,key,dt):
	if d.id==0 and VIDEO.has(key):return video(d,k,key,dt)
	var speed=.71 if key.begins_with("Punch_") else 1.12
	return sample_arm(d,k,key,MARK[key]*BANK.get_animation(key).step+dt*speed)

func overlay(pair,other,weight):
	for j in 2:pair[j]=pair[j].slerp(other[j],weight).normalized()

func stance(d,k,clock):
	# Played forth and back, so the loop has no seam.
	var u=pingpong(clock*10.,float(STANCE.size()-1))
	var i=mini(int(u),STANCE.size()-2)
	var w=u-i
	var frame=Vector3(d.facing,1.,d.facing)
	var pair=[]
	for n in 2:
		pair.append(STANCE[i][2*k+n].lerp(STANCE[i+1][2*k+n],w).normalized()*frame)
	return pair

func guard(d,k,clock):
	if d.id==0:return stance(d,k,clock)
	# A held portion of the return to guard, played back and forth without a cut.
	return sample_arm(d,k,"JabLeft",(47.+pingpong(clock*23.,46.))/30.)

func apply(d,b,layer):
	var i=d.id
	var t=layer.sample_time(b.clip_time)
	var clock=b.age+i*.63
	var weight=layer.blend(d)
	var style=layer.room(i)
	for event in layer.cue:
		style=minf(style,smoothstep(.042,.12,absf(t-event[0])))
	for k in 2:
		var pair=guard(d,k,clock)
		var rest=Reference.guard(d,k,layer.rhythm[i])
		var twist=rest[2]*style
		overlay(pair,rest,style*(.95 if i else .84))
		if layer.intensity[i]>.01:
			overlay(pair,sample_arm(d,k,"Bounce",(80.+pingpong(clock*30.,94.))/30.),minf(.45,layer.intensity[i]*.32)*(.25 if i else 1.))
		var foot=layer.feet[i]
		if b.current=="Guard" and foot.take_weight>.001:
			overlay(pair,sample_arm(d,k,foot.take,foot.take_at),foot.take_weight*(.15 if i else .56))
		var lock=0.
		# Overlap the return and the next windup in combinations.
		for e in layer.cue:
			var dt=t-e[0]
			if dt<-.36 or dt>.44:continue
			if i==b.moves.actor or b.moves.ribs:continue
			var key=select_clip(e,i,layer.pattern[i]==1 or "Pivot" in b.current)
			var mix=smoothstep(-.36,-.105,dt)*(1.-smoothstep(.085,.44,dt))
			if i!=e[2] and e[1]=="hit":mix*=.40
			var take=around(d,k,key,dt)
			if i==e[2]:
				var keyed=Reference.strike(d,k,e,dt)
				# Preserve the recorded arc of hooks and uppercuts.
				var straight=e[4] in ["jab","cross"]
				var working=(e[5]>0.)==(k==1)
				var amount=.88 if straight or not working else .22
				if not i and e[4]=="body":amount=.92
				# Keep the second paw in front while the striking paw folds.
				if i and not working:amount=.96
				# Leave the paired elbow pole unchanged on the contact frame.
				amount*=style
				overlay(take,keyed,amount)
				twist=lerpf(twist,keyed[2],amount*mix)
			else:
				twist*=1.-mix
			overlay(pair,take,mix)
			lock=maxf(lock,1.-smoothstep(.042,.153 if dt<0. else .22,absf(dt)))
		if i!=b.moves.actor and not b.moves.ribs:
			d.arms.extra_roll[k]=twist*weight*(1.-lock)
		b.moves.pose(d,k,pair,layer,t)
		var hit=layer.recoil(i)
		if hit>.001:
			var response="Hit_to_the_chest" if layer.to_ribs[i] else "Hit_to_the_head"
			overlay(pair,sample_arm(d,k,response,b.age-layer.last_impact[i]),minf(.42,.43*hit))
			var since=b.age-layer.last_impact[i]
			if layer.force[i]>.7 and since>.065:
				overlay(pair,sample_arm(d,k,"Hit_knockback",since),hit*.34*smoothstep(.065,.14,since))
		if layer.mixamo.weights[i] > 0.0:
			var captured: Array = layer.mixamo.frames[i]
			overlay(pair, [captured[2*k], captured[2*k+1]], layer.mixamo.weights[i])
		var j=b.motion_layer.shoulder(d,k)
		var lower=j+(1 if i else 2)
		var s=d.rig.get_bone_pose_position(j)
		var original=d.rig.get_bone_pose_position(lower)
		var e=s+pair[0]*d.arms.length_a
		var goal=e+pair[1]*d.arms.length_b
		# The paired motion supplies the contact point only. Keep the
		# recorded elbow pole on the same side of the shoulder-wrist axis.
		goal=b.moves.anchor(d,b,k,e,goal,t)
		goal=d.hands[k].position.lerp(goal,weight*(1.-lock))
		var pole=(original-s).lerp(e-s,weight*(1.-.52*lock))
		d.rig.set_bone_pose_position(lower,d.arms.elbow_ik(s,goal,pole))
		d.hands[k].position=goal

func clinch_pole(d,k,layer,t,closed):
	var pair=guard(d,k,t)
	if not closed:
		for e in layer.plan:
			if d.id==e[1]:
				var key="BodyHookLeft" if k else "BodyHookRight"
				overlay(pair,around(d,k,key,t-e[0]),1.-smoothstep(.085,.39,absf(t-e[0])))
	return pair[0]
