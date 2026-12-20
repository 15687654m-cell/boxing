shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 albedo : source_color = vec4(1.);
uniform bool hair=false;
uniform bool skin_surface=false;
uniform bool custom_color=false;
uniform bool athlete=false;
uniform bool full_lighting=true;
uniform vec4 team_color : source_color=vec4(1.,.51,.07,1.);
uniform bool fabric = false;
uniform bool fur = false;
uniform vec4 omit = vec4(0.);
uniform vec4 spot = vec4(0.);
uniform vec4 cheek_l = vec4(0.);
uniform vec4 cheek_r = vec4(0.);
uniform vec4 ribs = vec4(0.);
uniform vec4 chest_l = vec4(0.);
uniform vec4 chest_r = vec4(0.);
uniform float sweat = 0.;
uniform float strain = 0.;
uniform float abdomen = 0.;
uniform vec3 up_axis = vec3(0.,1.,0.);
uniform vec3 belly = vec3(0.,1.,0.);
varying vec3 world_pos;
float grain(vec2 q){
	vec3 z = fract(q.xyx * vec3(.1031,.1030,.0973));
	z += dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
void vertex() {
	float radius = fur ? .159 : .115;
	float d = distance(VERTEX,spot.xyz)/radius;
	float compression=1.-smoothstep(.08,1.0,d);
	VERTEX -= normalize(NORMAL)*compression*spot.w*.016;
	if (fabric && UV2.x>.5){
		float fold = sin(dot(VERTEX-belly,up_axis)*318.+UV.x*21.);
		VERTEX += (up_axis*.0022 + NORMAL*(.00075*fold+.0011))*strain;
	}
	if (!fur) {
		VERTEX += NORMAL*abdomen*(1.-smoothstep(.025,.158,distance(VERTEX,belly)))*.006;
		VERTEX.y = max(.001,VERTEX.y);
	}
	world_pos=VERTEX;
}
float mark(vec4 center,float radius){
	return center.w * (1.-smoothstep(.14,1.,distance(world_pos,center.xyz)/radius));
}
float contusion(vec4 center,vec2 coord) {
	vec3 d=world_pos-center.xyz;
	float h=dot(d,up_axis);
	float n=grain(floor(coord*94.0))-.5;
	float outline=length(d+h*.24*up_axis)*mix(1.05,.86,center.w)+.005*n;
	return center.w*(1.-smoothstep(.012,.077,outline));
}
void fragment() {
	if (omit.w>0.0 && distance(world_pos,omit.xyz)<omit.w) {discard;}
	if (athlete && omit.w>0. && UV2.y>.5) { discard; }
	vec4 tex = texture(atlas, UV);
	if (athlete && tex.a<.38){discard;}
	vec3 c=tex.rgb*albedo.rgb;
	float kit_mask=fabric ? UV2.x : 0.;
	float strands=hair ? 1. : 0.;
	if (custom_color && kit_mask>.5){
		float lightness=clamp(.65+1.6*max(c.r,max(c.g,c.b)),.55,1.42);
		c=team_color.rgb*lightness;
	}
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
	float grazing=1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	if (athlete && full_lighting) {
		float rim=pow(grazing,3.);
		float fine=1.-smoothstep(.9,2.4,length(VERTEX));
		if (strands>.35) {
			float thread=sin(UV.x*1487.+cos(UV.y*94.)*2.7);
			c*=1.+thread*.04*fine;
			c+=rim*vec3(.035,.044,.086);
		} else if (kit_mask>.31) {
			float fabric_lod=1.-smoothstep(.00014,.00064,length(fwidth(UV)));
			float thread=sin(UV.y*8260.)*sin(UV.x*5750.);
			c*=1.+thread*.035*fabric_lod;
		} else {
			c+=rim*vec3(.034,.012,.007);
		}
	}
	if (skin_surface){
		float bruising = max(max(mark(cheek_l,.054),mark(cheek_r,.054)),mark(ribs,.104));
		float flush = mark(spot,.117);
		float noise = grain(floor(UV*490.));
		vec3 hue=mix(vec3(.94,.39,.33),vec3(.39,.20,.43),smoothstep(.38,1.,bruising));
		c=mix(c,c*hue,clamp(bruising*(.76+.15*noise)+.22*flush,0.,.86));
		float chest=max(contusion(chest_l,UV),contusion(chest_r,UV));
		vec3 tint=mix(vec3(.94,.49,.42),vec3(.39,.20,.455),smoothstep(.13,.60,chest));
		c*=mix(vec3(1.),tint,clamp(chest*(.93+.09*noise),0.,.9));
		vec2 grid = UV * vec2(430.,324.);
		float drops = smoothstep(.91,.975,grain(floor(grid))) * (1.-smoothstep(.06,.27,length(fract(grid)-.5)));
		c+=vec3(.14,.155,.17)*sweat*drops;
		ROUGHNESS = clamp(.83-sweat*(.29+drops*.14),.36,1.);
		SPECULAR = .16+sweat*.13;
	} else {
		float fold = sin(dot(world_pos-belly,up_axis)*318.+UV.x*21.);
		if (kit_mask>.24){c*=1.-strain*.061*(1.-fold);}
		if(strands>.32){c*=.95+.045*cos(UV.x*1074.+sin(UV.y*80.));}
		ROUGHNESS=fur?.9:.73;
		SPECULAR=.23;
		if (strands>.32) { ROUGHNESS=.49; SPECULAR=.33; }
	}
	// Compress only the brightest texels, preserving the original hue.
	float peak=max(c.r,max(c.g,c.b));
	float excess=max(peak-.64,0.);
	ALBEDO=c*(1.-.36*excess/(.46+excess));
}
