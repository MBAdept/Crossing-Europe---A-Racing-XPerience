// Screen post of the mode "Modern" (R8, contract wave 7; scripts/race3d/layers/post.gd): canvas layer 1, above the
// 3D picture, below the overlays (2) and the HUD (5). Only at "Effekte: Voll", and only while there is something to
// show (the layer is hidden otherwise – no copy of the picture):
//  * drops of rain on the lens: each drop shows the picture behind it upside down and a little magnified, with a
//    soft highlight; it may only brighten what is behind it (max), never darken the road (contract: nothing darkens
//    what the player has to see)
//  * speed: from a high speed a light zoom blur in the outer seventh of each side, fading out below the horizon –
//    never in the middle, about 1 % at most on the road surface; at most blur_max of the blurred picture at the very
//    edge (the layer sets speed 0 in a tunnel)
// Everything comes from uniforms set per frame from view time (no TIME, Rule 10).
shader_type canvas_item;
render_mode unshaded;

const int MAX_DROPS = 16;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform float speed = 0.0;                  // 0 … 1: strength of the speed effect
uniform float blur_max = 0.25;              // share of the blurred picture at full speed, at the very edge
uniform vec4 drops[MAX_DROPS];              // xy centre (rect pixels), z radius (pixels), w strength 0 … 1
uniform int drop_count = 0;

void fragment() {
	vec2 suv = SCREEN_UV;
	vec3 base = texture(screen_tex, suv).rgb;
	vec3 col = base;
	if (speed > 0.0) {
		// the outer seventh of each side (a roadside sign is there only in its last moments), fading out below the
		// horizon (near 0.45)
		float side = smoothstep(0.36, 0.49, abs(UV.x - 0.5));
		float above = 1.0 - smoothstep(0.50, 0.66, UV.y);
		float m = side * above * speed * blur_max;
		if (m > 0.001) {
			// a zoom blur towards the vanishing point: 10 samples over at most a tenth of the way, each pixel starting
			// at its own fixed offset (interleaved gradient noise of the pixel position – no TIME, Rule 10) so the
			// samples blend into a streak instead of showing as ghost images
			vec2 to_c = (vec2(0.5, 0.45) - suv) * 0.010 * speed;
			float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			vec3 acc = vec3(0.0);
			for (int i = 0; i < 10; i++) {
				acc += texture(screen_tex, suv + to_c * (float(i) + jit)).rgb;
			}
			col = mix(col, acc / 10.0, m);
		}
	}
	vec2 p = UV * rect_size;
	for (int i = 0; i < MAX_DROPS; i++) {
		if (i >= drop_count) {
			break;
		}
		vec4 dr = drops[i];
		vec2 d = (p - dr.xy) / dr.z;
		float q = dot(d, d);
		if (q >= 1.0 || dr.w <= 0.0) {
			continue;
		}
		// a lens: the picture around the drop upside down – magnified in the middle (1.7×), squeezed towards the rim
		// (0.7×, a fisheye) – and taken a little from above (lights, sky)
		vec2 src = dr.xy - (p - dr.xy) * (0.6 + 0.9 * q) - vec2(0.0, dr.z * 1.2);
		vec3 refr = texture(screen_tex, clamp(src / rect_size, vec2(0.0), vec2(1.0))).rgb;   // the rect covers the screen
		vec2 dn = normalize(d + vec2(1.0e-4));
		// a glint on the upper left and a thin bright caustic along the lower right rim
		float hl = pow(max(dot(-dn, vec2(0.6, 0.8)), 0.0), 10.0) * smoothstep(0.35, 0.8, q) * 0.30;
		float ring = smoothstep(0.55, 0.9, q) * (1.0 - smoothstep(0.9, 1.0, q));
		float caustic = ring * max(dot(dn, vec2(0.6, 0.8)), 0.0) * 0.18;
		float a = dr.w * (1.0 - smoothstep(0.8, 1.0, q));
		col = mix(col, max(col, refr * 0.92 + vec3(hl + caustic)), a);
	}
	COLOR = vec4(col, 1.0);
}
