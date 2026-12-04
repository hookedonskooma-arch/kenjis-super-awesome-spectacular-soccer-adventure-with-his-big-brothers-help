shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Shield and glyph geometry adapted from Ashen Survival's original sigil.gdshader.
uniform vec4 tint : source_color = vec4(1.0);
uniform float age = 0.0;
uniform float opacity = 1.0;
uniform int kind = 0;
float trace(float value, float width) {
 return 1.0 - smoothstep(width, width + max(fwidth(value), 0.002), abs(value));
}
void fragment() {
 vec2 p = UV * 2.0 - 1.0;
 float r = length(p);
 float a = atan(p.y,p.x);
 float ring = trace(r - 0.67, 0.018) + 0.22 * exp(-abs(r - 0.67)*25.0);
 float mask = pow(max(0.0,1.0-r),3.0);
 if (kind == 1) mask = ring;
 if (kind == 2) {
  float curl = sin(p.y*8.0-age*19.0)*0.12 + sin(p.y*17.0+age*11.0)*0.04;
  float width = 0.32 * (1.0-UV.y) + 0.03;
  mask = pow(max(0.0,1.0-abs(p.x+curl)/width),1.8) * smoothstep(-1.0,-0.65,p.y) * (1.0-smoothstep(0.65,1.0,p.y));
 }
 if (kind == 3) {
  float shield = max(-p.y - 0.66, max(abs(p.x) - 0.65, abs(p.x) + p.y * 0.70 - 0.59));
  float inside = 1.0-smoothstep(-0.048,-0.012,shield);
  mask = trace(shield,0.012) + 0.46*trace(shield+0.068,0.006);
  mask += (0.60*trace(p.x,0.009) + 0.63*trace(p.y+abs(p.x)*0.67+0.16,0.010))*inside;
  mask += inside*0.05;
 }
 if (kind == 4) mask = ring + trace(r-0.83,0.009) + trace(abs(p.x)+abs(p.y)-0.62,0.009)*0.6;
 if (kind == 5) mask = ring + trace(abs(p.x)+abs(p.y)-0.59,0.011)*0.7;
 ALBEDO = tint.rgb * 1.15;
 ALPHA = clamp(mask * opacity * tint.a * (1.0-smoothstep(0.92,1.0,r)),0.0,1.0);
}
