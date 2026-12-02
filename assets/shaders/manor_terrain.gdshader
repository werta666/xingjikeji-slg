shader_type canvas_item;

uniform sampler2D splat_tex : filter_linear, repeat_disable;
uniform sampler2D water_mask_tex : filter_linear, repeat_disable;
uniform sampler2D tex_meadow : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_water : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_coal : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_swamp : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_road : filter_linear_mipmap, repeat_enable;
uniform float tile_repeat = 26.0;
uniform float freeze_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	vec2 tiled_uv = uv * tile_repeat;
	vec4 splat = texture(splat_tex, uv);
	vec4 wmask = texture(water_mask_tex, uv);

	// Animated gentle river ripple
	vec2 water_uv = tiled_uv + vec2(TIME * 0.035, sin(TIME * 0.4 + uv.x * 18.0) * 0.015);
	vec3 col_meadow = texture(tex_meadow, tiled_uv).rgb;
	vec3 col_coal = texture(tex_coal, tiled_uv * 1.15).rgb;
	vec3 col_swamp = texture(tex_swamp, tiled_uv).rgb;
	vec3 col_road = texture(tex_road, tiled_uv * 1.3).rgb;
	vec3 col_water = texture(tex_water, water_uv).rgb;

	// Blend land layers smoothly (R=coal/rock, G=swamp, B=dirt road/shore, rest=meadow)
	float w_coal = clamp(splat.r, 0.0, 1.0);
	float w_swamp = clamp(splat.g, 0.0, 1.0);
	float w_road = clamp(splat.b, 0.0, 1.0);
	float w_meadow = max(0.0, 1.0 - w_coal - w_swamp - w_road);
	float norm = w_meadow + w_coal + w_swamp + w_road + 0.0001;

	vec3 land = (col_meadow * w_meadow + col_coal * w_coal + col_swamp * w_swamp + col_road * w_road) / norm;

	// Subtle macro hill shading variation for organic Manor Lords depth
	float macro_shade = 0.90 + 0.20 * sin(uv.x * 22.0) * cos(uv.y * 19.0);
	land *= macro_shade;

	// Snow peaks on high elevation (wmask.g) — textured rocky snow
	vec3 snow_col = mix(col_coal * 1.55, vec3(0.76, 0.82, 0.88), 0.48);
	land = mix(land, snow_col, smoothstep(0.45, 0.92, wmask.g) * 0.82);

	// Water blending with sandy shore edge (wmask.r = water depth, wmask.b = spring glow)
	float water_w = smoothstep(0.28, 0.62, wmask.r);
	float shore_w = smoothstep(0.12, 0.30, wmask.r) * (1.0 - water_w);
	land = mix(land, col_road * 0.92, shore_w * 0.75);

	// Blizzard freezes surface water into pale blue ice
	vec3 frozen_water = mix(col_water, vec3(0.70, 0.86, 0.95), freeze_amount * 0.78);
	// Groundwater springs shimmer bright aqua
	frozen_water = mix(frozen_water, vec3(0.36, 0.88, 0.96), smoothstep(0.2, 0.8, wmask.b) * 0.65);

	vec3 final_col = mix(land, frozen_water, water_w);
	// Animated subtle shoreline white foam along river/lake edges
	float foam = smoothstep(0.24, 0.34, wmask.r) * (1.0 - smoothstep(0.36, 0.50, wmask.r)) * (0.45 + 0.55 * sin(TIME * 2.4 + uv.x * 48.0 + uv.y * 42.0));
	final_col = mix(final_col, vec3(0.84, 0.92, 0.96), foam * 0.38 * (1.0 - freeze_amount));
	// Blizzard light snow dusting on land
	final_col = mix(final_col, vec3(0.86, 0.91, 0.96), freeze_amount * 0.32 * (1.0 - water_w));

	COLOR = vec4(final_col, 1.0);
}
