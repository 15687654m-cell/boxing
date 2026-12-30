shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 albedo : source_color = vec4(1.);
uniform bool solid_color=false;
uniform bool rapi_body=false;
uniform bool rapi_face=false;
uniform bool show_pigment=false;
uniform bool hair=false;
uniform bool skin_surface=false;
uniform bool custom_color=false;
uniform bool athlete=false;
uniform bool full_lighting=true;
uniform vec4 team_color : source_color=vec4(1.,.51,.07,1.);
uniform bool fabric = false;
uniform bool bare_torso = false;
uniform float bare_torso_cut = 1.08;
uniform bool bare_lower = false;
uniform float bare_lower_cut = 1.02;
uniform bool fur = false;
uniform vec4 omit = vec4(0.);
uniform vec4 spot = vec4(0.);
uniform vec4 cheek_l = vec4(0.);
uniform vec4 cheek_r = vec4(0.);
uniform vec4 ribs = vec4(0.);
uniform vec4 chest_l = vec4(0.);
uniform vec4 chest_r = vec4(0.);
uniform mat4 head_to_rest;
uniform vec3 marks=vec3(0.);
varying vec3 rest_position;
uniform bool ringside_detail=true;
uniform vec4 contact_a=vec4(0.);
uniform vec4 contact_b=vec4(0.);
uniform vec4 contact_c=vec4(0.);
uniform vec4 contact_d=vec4(0.);
uniform vec4 contact_e=vec4(0.);
uniform vec4 contact_f=vec4(0.);
uniform vec4 contact_g=vec4(0.);
uniform vec4 contact_h=vec4(0.);
uniform float drip_clock=0.;
uniform float sweat = 0.;
uniform float strain = 0.;
uniform float abdomen = 0.;
uniform vec3 tissue_offset = vec3(0.);
uniform vec3 up_axis = vec3(0.,1.,0.);
uniform vec3 belly = vec3(0.,1.,0.);
varying vec3 world_pos;
float grain(vec2 q){
	vec3 z = fract(q.xyx * vec3(.1031,.1030,.0973));
	z += dot(z,z.yzx+33.33);
	return fract((z.x+z.y)*z.z);
}
// Continuous variation in bind space. Fade it below pixel resolution.
float skin_grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.),vec2(1.),fract(p));
	float top = mix(grain(cell),grain(cell+vec2(1.,0.)),t.x);
	float bottom = mix(grain(cell+vec2(0.,1.)),grain(cell+vec2(1.)),t.x);
	return mix(top,bottom,t.y);
}
uniform mat4 hair_upper;
uniform mat4 hair_pelvis;
uniform vec3 hair_shoulder0;
uniform vec3 hair_shoulder1;
uniform vec3 hair_elbow0;
uniform vec3 hair_elbow1;

vec3 avoid_arm(vec3 world,vec3 a,vec3 b,vec3 side) {
	vec3 axis=b-a;
	float u=clamp(dot(world-a,axis)/max(.00001,dot(axis,axis)),0.,1.);
	vec3 d=world-(a+u*axis);
	float gap=length(d);
	float limit=mix(.073,.051,u);
	return world+normalize(d+side*.0001)*max(limit-gap,0.);
}

vec3 keep_hair_outside(vec3 world,vec3 tag) {
	float weight=clamp(tag.r+tag.g,0.,1.);
	if (weight<.001) return world;
	vec3 front=vec3(hair_upper[0].z,hair_upper[1].z,hair_upper[2].z);
	vec3 dir=tag.r>tag.g ? -front : front;
	vec3 q=avoid_arm(world,hair_shoulder0,hair_elbow0,dir);
	q=avoid_arm(q,hair_shoulder1,hair_elbow1,dir);
	vec3 p=(hair_upper*vec4(q,1.)).xyz;
	if(tag.r>tag.g) {
		float upper=.109-.022*(1.-smoothstep(1.11,1.27,p.y));
		upper-=.038*smoothstep(1.375,1.453,p.y);
		q-=front*max(p.z+upper,0.)*smoothstep(.965,1.14,p.y);
		vec3 low=(hair_pelvis*vec4(q,1.)).xyz;
		vec3 forward=vec3(hair_pelvis[0].z,hair_pelvis[1].z,hair_pelvis[2].z);
		float depth=.097+.073*(1.-smoothstep(.965,1.109,low.y));
		q-=forward*max(low.z+depth,0.)*smoothstep(.44,.62,tag.b);
	} else {
		float skin=.054+.149*(1.-smoothstep(1.215,1.404,p.y));
		float gap=skin-p.z;
		for(int j=0;j<2;j++) {
			vec3 center=j==0 ? chest_l.xyz : chest_r.xyz;
			vec3 d=q-center;
			float h=dot(d,front);
			float cross_section=max(0.,.0112-dot(d,d)+h*h);
			if(cross_section>0.) gap=max(gap,sqrt(cross_section)-h);
		}
		q+=front*max(0.,gap);
	}
	return mix(world,q,weight);
}

void vertex() {
	rest_position=rapi_body ? vec3(UV2,COLOR.b*.06) : (head_to_rest*vec4(VERTEX,1.)).xyz;
	float radius = fur ? .159 : .115;
	float d = distance(VERTEX,spot.xyz)/radius;
	float compression=1.-smoothstep(.08,1.0,d);
	VERTEX -= normalize(NORMAL)*compression*spot.w*.016;
	if (fabric && UV2.x>.5){
		float fold = sin(dot(VERTEX-belly,up_axis)*318.+UV.x*21.);
		VERTEX += (up_axis*.0022 + NORMAL*(.00075*fold+.0011))*strain;
	}
	if (hair) VERTEX=keep_hair_outside(VERTEX,COLOR.rgb);
	if (!fur) {
		if (skin_surface || fabric) {
			float weight=1.-smoothstep(.025,.158,distance(VERTEX,belly));
			VERTEX += (tissue_offset + NORMAL*abdomen*.004)*weight;
		}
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
	float n=skin_grain(coord*94.0)-.5;
	float outline=length(d+h*.24*up_axis)*mix(1.05,.86,center.w)+.005*n;
	return center.w*(1.-smoothstep(.012,.077,outline));
}
// Short, antialiased traces on the face in its bind pose, in metres.
// The outside ends of the brows are above the eye masks.
float trace_line(vec2 p,vec2 a,vec2 b,float start_width,float end_width,float aa) {
	vec2 path=b-a;
	float u=clamp(dot(p-a,path)/max(.0000001,dot(path,path)),0.,1.);
	float dist=length(p-a-u*path);
	float width=mix(start_width,end_width,u);
	return 1.-smoothstep(width-aa,width+aa,dist);
}
vec3 facial_marks(vec3 base,vec3 p,vec3 amount,float aa){
	float signed_side=sign(p.x);
	vec2 brow=vec2(abs(p.x),p.y)-(rapi_face ? vec2(.040,1.525) : vec2(.048,1.534));
	float bruise=signed_side<0.?amount.y:amount.z;
	float line=trace_line(brow,vec2(-.008,.003),vec2(.006,-.001),.0014,.0020,aa);
	line=max(line,trace_line(brow,vec2(.006,-.001),vec2(.012,-.005),.0018,.0006,aa));
	float tail=trace_line(brow,vec2(.011,-.004),vec2(.014,-.005-.018*bruise),.00105,.00066,aa);
	float nose=trace_line(p.xy,vec2(.005,1.480),vec2(.0057,1.476-.009*amount.x),.00166,.00105,aa);
	nose=max(nose,trace_line(p.xy,vec2(.0057,1.476-.009*amount.x),vec2(.007,1.475-.013*amount.x),.0011,.00072,aa));
	float tint=bruise*(1.-smoothstep(.001,.019,length(brow*vec2(.7,1.38))));
	float front=(rapi_face ? smoothstep(.015,.035,p.z) : smoothstep(.033,.050,p.z))*(1.-smoothstep(.080,.093,p.z));
	base*=mix(vec3(1.),vec3(.86,.43,.48),front*tint*.58);
	float strength=front*max(amount.x*nose,bruise*max(line,tail*smoothstep(.30,.75,bruise)));
	return mix(base,vec3(.21,.006,.009),min(strength*1.52,.88));
}
float recent_marks(vec2 uv) {
	float a=max(contusion(contact_a,uv),contusion(contact_b,uv));
	float b=max(contusion(contact_c,uv),contusion(contact_d,uv));
	float c=max(contusion(contact_e,uv),contusion(contact_f,uv));
	float d=max(contusion(contact_g,uv),contusion(contact_h,uv));
	return max(max(a,b),max(c,d));
}
// A small moving bead pulls a tapered wet trail down the skin. The path is
// evaluated in the model's bind space, so it remains attached while she moves.
float sweat_stream(vec3 p, float x, float top, float bottom, float seed, float clock, float heat, float aa) {
	float u = fract(clock * (.145 + .018 * seed) + seed);
	float y = mix(top, bottom, u);
	float fade = smoothstep(.025, .16, u) * (1. - smoothstep(.83, 1., u));
	vec2 q = vec2(abs(p.x) - x, p.y - y);
	float tip = 1. - smoothstep(.0010 + aa, .0025 + aa, length(q * vec2(.82, 1.12)));
	float trail = trace_line(q, vec2(0., top - y), vec2(0., 0.), .00105, .00030, aa);
	float front = smoothstep(.020, .036, p.z);
	return (tip + trail * .78) * heat * fade * front;
}
void fragment() {
	// Clip the whole upper clothing section, including the thin straps;
	// the Body mesh underneath remains visible as bare skin.
	if (fabric && ((bare_torso && world_pos.y>bare_torso_cut) || (bare_lower && world_pos.y<bare_lower_cut))) {discard;}
	if (omit.w>0.0 && distance(world_pos,omit.xyz)<omit.w) {discard;}
	if (athlete && omit.w>0. && UV2.y>.5) { discard; }
	vec4 tex = solid_color ? vec4(1.) : texture(atlas, UV);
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
		float aa=clamp(length(fwidth(rest_position.xy))*.43,.00027,.004);
		if(rapi_body && show_pigment) {
			c=mix(c, c*vec3(.86,.56,.58), COLOR.r*.78);
			c=mix(c, c*vec3(.81,.63,.66), COLOR.g*.80);
		}
		if(!rapi_body && dot(marks,marks)>.00001){
			c=facial_marks(c,rest_position,marks,aa);
		}
		float bruising = max(max(mark(cheek_l,.054),mark(cheek_r,.054)),mark(ribs,.104));
		if (rapi_face) {
			float side=rest_position.x<0. ? cheek_l.w : cheek_r.w;
			vec2 cheek=vec2(abs(rest_position.x)-.036,rest_position.y-1.484);
			float mask=(1.-smoothstep(.007,.032,length(cheek*vec2(.89,1.32))))*smoothstep(.01,.033,rest_position.z);
			bruising=max(bruising,side*mask);
		}
		vec2 coords = rapi_body ? rest_position.xy : UV;
		if (ringside_detail) {
			bruising=max(bruising,recent_marks(coords));
		}
		float flush = mark(spot,.117);
		float noise = skin_grain(coords*99.);
		float chest=max(contusion(chest_l,coords),contusion(chest_r,coords));
		// Rib, soft tissue and contact masks may describe the same blow.
		// Combine their coverage before tinting to avoid a dark stacked patch.
		float coverage = clamp(max(bruising,chest),0.,1.);
		vec3 hue=mix(vec3(.94,.46,.39),vec3(.50,.29,.49),smoothstep(.32,.96,coverage));
		c=mix(c,c*hue,clamp(coverage*(.73+.11*noise)+.17*flush,0.,.78));
		if (rapi_body || rapi_face) {
			float fine = 1.-smoothstep(.0008,.0032,length(fwidth(rest_position.xy)));
			float pores = skin_grain(rest_position.xy*358.)-.5;
			c *= 1.+.021*(noise-.5)+.026*fine*pores;
		}
		float drops = 0.;
		if (ringside_detail) {
			float heat = 1. - (1. - sweat) * (1. - sweat);
			float fresnel = pow(grazing, 2.);
			float streams = 0.;
			if (rapi_body) {
				streams = max(streams,sweat_stream(rest_position,.084,1.375,1.295,.36,drip_clock,heat,aa));
				streams = max(streams,sweat_stream(rest_position,.037,1.205,1.030,.85,drip_clock,heat,aa));
			}
			streams = max(streams, sweat_stream(rest_position, .055, 1.548, 1.455, .17, drip_clock, heat, aa));
			streams = max(streams, sweat_stream(rest_position, .055, 1.548, 1.455, .71, drip_clock, heat, aa));
			streams = max(streams, sweat_stream(rest_position, .137, 1.421, 1.335, .39, drip_clock, heat, aa));
			streams = max(streams, sweat_stream(rest_position, .137, 1.421, 1.335, .83, drip_clock, heat, aa));
			c = c * (1. - heat * .045) + vec3(.055, .058, .069) * heat * (.20 + fresnel);
			// Darker wet channel with a narrow specular edge, not a field of white dots.
			c = mix(c, c * vec3(.72, .76, .80), streams * .20);
			c += vec3(.20, .235, .27) * streams * .68;
			drops = streams;
		}
		ROUGHNESS = clamp(.83 - sweat * (.29 + drops * .14), .36, 1.);
		SPECULAR = .16+sweat*.13;
		if (ringside_detail) {
			ROUGHNESS=max(.225,ROUGHNESS-sweat*.162);
			SPECULAR+=.135*sweat;
		}
		if (rapi_body || rapi_face) {
			float wet = clamp(sweat,0.,1.);
			ROUGHNESS = clamp(.77-.25*wet-.12*drops,.40,.80);
			SPECULAR = .155+.104*wet+.079*drops;
		}
	} else {
		float fold = sin(dot(world_pos-belly,up_axis)*318.+UV.x*21.);
		if (kit_mask>.24){c*=1.-strain*.061*(1.-fold);}
		if(strands>.32){c*=.95+.045*cos(UV.x*1074.+sin(UV.y*80.));}
		ROUGHNESS=fur?.9:.73;
		SPECULAR=.23;
		if (strands>.32) { ROUGHNESS=.49; SPECULAR=.33; }
		if (ringside_detail && fur) {
			float impact=max(max(mark(cheek_l,.059),mark(cheek_r,.059)),recent_marks(UV));
			c*=mix(vec3(1.),vec3(.78,.45,.45),impact*.8)*(1.-sweat*.077);
			ROUGHNESS-=.23*sweat;
			SPECULAR+=.09*sweat;
		}
		if (ringside_detail && kit_mask>.24) { ROUGHNESS-=.1*sweat; }
	}
	// Compress only the brightest texels, preserving the original hue.
	float peak=max(c.r,max(c.g,c.b));
	float excess=max(peak-.64,0.);
	ALBEDO=(rapi_face || rapi_body) ? c : c*(1.-.36*excess/(.46+excess));
}
