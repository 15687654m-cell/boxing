shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leather : filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pores : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color;
uniform vec4 trim : source_color;
uniform bool paired = false;
uniform bool metallic_trim = false;
uniform bool metallic_shell = false;
varying vec3 local_point;
void vertex(){
	local_point = VERTEX;
}
void fragment(){
	vec3 body = max(tint.rgb,vec3(.009,.010,.014));
	vec3 edge = max(trim.rgb,vec3(.010,.012,.017));
	if (paired) {
		float mask = texture(leather,UV).r;
		float metallic = mix(float(metallic_shell),float(metallic_trim),mask);
		float pores_r = texture(pores, UV*3.).r;
		ALBEDO = mix(body,edge,mask);
		NORMAL_MAP = texture(grain,UV*3.).rgb;
		NORMAL_MAP_DEPTH = .36;
		ROUGHNESS = clamp(.33 + .29*pores_r-.18*metallic,.23,.70);
		METALLIC = metallic*.64;
	} else {
		vec3 badge = vec3(.014,.019,.032);
		vec3 ink = body*COLOR.r+edge*COLOR.g+vec3(.033,.039,.056)*COLOR.b;
		float pad = 1.-dot(COLOR.rgb,vec3(1.));
		vec3 cell = fract(floor(local_point*980.) * vec3(.1031,.1030,.0973));
		cell += dot(cell,cell.yxz+33.33);
		float grain_value = fract((cell.x+cell.y)*cell.z)-.5;
		ALBEDO = (ink+badge*pad)*(1.+grain_value*.046);
		ROUGHNESS = .38+.19*COLOR.b+.08*grain_value;
		METALLIC = .45*(float(metallic_trim)*COLOR.g+float(metallic_shell)*COLOR.r);
	}
	SPECULAR = .42;
}
