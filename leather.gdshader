shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leather : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.,.2,.12,1.);
void fragment() {
	vec3 base = texture(leather, UV).rgb;
	float warm_ink = base.r - max(base.g,base.b)*.72;
	float mask = smoothstep(.018,.155,warm_ink);
	vec3 dyed = tint.rgb * (base.r * 1.11) + vec3(.021*base.r);
	ALBEDO = mix(base,dyed,mask);
	ROUGHNESS = mix(.65,.5,mask);
	SPECULAR = .23;
}
