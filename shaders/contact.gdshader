shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float strength=.3;
void fragment(){
	vec2 p=(UV-vec2(.5))*2.;
	float alpha=pow(max(0.,1.-dot(p,p)),2.5);
	ALBEDO=vec3(.039,.017,.024);
	ALPHA=strength*alpha;
}
