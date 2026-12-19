shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 albedo : source_color = vec4(1.);
uniform int fighter_style=0;
uniform bool athlete=false;
uniform bool full_lighting=true;
uniform vec4 team_color : source_color=vec4(1.,.51,.07,1.);
uniform float close_eyes=0.;
uniform float speak=0.;
uniform bool lining = false;
uniform bool fabric = false;
uniform bool fur = false;
uniform bool cutout = false;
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
	bool suit=fighter_style==0 ? (UV.y<.593 || UV.y>.701 && UV.y<.90) : (UV.y<.727 || UV.y>.822);
	if (fabric || (athlete && UV.y>.5 && suit)){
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
	vec2 p=UV;
	bool face=athlete && p.x<.50 && p.y<.50;
	if(face){
		float lid=1.-smoothstep(.017,.041,abs(p.y-.268));
		p.y+=(p.y-.268)*close_eyes*4.*lid;
		float jaw=1.-smoothstep(.004,.023,abs(p.y-.359));
		p.y-=(p.y-.359)*speak*.71*jaw;
	}
	vec4 tex = texture(atlas, p);
	if (cutout && tex.a<.38){discard;}
	vec3 c = (lining ? vec3(1.) : tex.rgb)*albedo.rgb;
	float kit_mask=athlete ? tex.a : 0.;
	float strands=athlete ? smoothstep(.23,.71,UV2.x) : 0.;
	if (athlete){
		c*=mix(vec3(1.),team_color.rgb,kit_mask);
		// Red-brown root colour, strand highlight and baked soft occlusion.
		float fiber=UV.x*438.+4.1*sin(UV.y*23.+UV.x*18.);
		float shine=exp(-pow(abs((UV.y-.182)*13.),2.));
		float sheen=clamp(UV2.y*.92+.105*shine+.038*sin(fiber),0.,1.);
		float shade=1.-clamp(UV2.y,0.,1.);
		c*=mix(vec3(1.),vec3(.54,.42,.41),shade*.89);
		vec3 locks=mix(vec3(.105,.009,.017),vec3(.76,.107,.049),sheen);
		if(fighter_style==1)locks=mix(vec3(.008,.009,.028),vec3(.11,.145,.32),sheen*sheen);
		if(fighter_style==2)locks=mix(vec3(.25,.125,.095),vec3(1.,.876,.62),sheen);
		if(fighter_style==2 && face && abs(p.y-.268)<.025 && abs(abs(p.x-.25)-.062)<.021 && c.b>c.r*1.35){
			c=vec3(c.g,c.r,c.b*.68);
		}
		c=mix(c,locks,strands);
	}
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
	float grazing=1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	if (athlete && full_lighting) {
		float rim=pow(grazing,3.);
		float fine=1.-smoothstep(.9,2.4,length(VERTEX));
		if (strands>.35) {
			float thread=sin(UV.x*1487.+cos(UV.y*94.)*2.7);
			c*=1.+thread*.04*fine;
			c+=rim*(fighter_style==1 ? vec3(.035,.044,.086) : vec3(.082,.036,.023));
		} else if (kit_mask>.31) {
			float fabric_lod=1.-smoothstep(.00014,.00064,length(fwidth(UV)));
			float thread=sin(UV.y*8260.)*sin(UV.x*5750.);
			c*=1.+thread*.035*fabric_lod;
		} else {
			c+=rim*vec3(.034,.012,.007);
		}
	}
	if (!fabric && !fur && kit_mask<.24 && strands<.32 && (face || !athlete || UV.y>.5 || UV.x>.5)){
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
		if (fabric || kit_mask>.24){c*=1.-strain*.061*(1.-fold);}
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
