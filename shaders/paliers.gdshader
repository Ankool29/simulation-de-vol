shader_type canvas_item;
// Style pixel : couleurs ramenées à des paliers (ciel en bandes, aplats plus nets) sur l'image finale du monde 3D.
uniform float paliers = 28.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(floor(c.rgb * paliers + 0.5) / paliers, c.a);
}
