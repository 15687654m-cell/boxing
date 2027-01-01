shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leather : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.,.2,.12,1.);
uniform vec4 trim : source_color = vec4(1.);
uniform bool metallic_trim = false;
uniform bool metallic_shell = false;
void fragment() {
	vec3 base = texture(leather, UV).rgb;
	float warm_ink = base.r - max(base.g,base.b)*.72;
	float mask = smoothstep(.018,.155,warm_ink);
	vec3 dyed = tint.rgb * (base.r * 1.11) + vec3(.021*base.r);
	ALBEDO = mix(max(trim.rgb,vec3(.015))*(.36+.64*base.r),dyed,mask);
	METALLIC = mix(float(metallic_trim),float(metallic_shell),mask)*.45;
	ROUGHNESS = mix(.65,.5,mask);
	SPECULAR = .23;
}
