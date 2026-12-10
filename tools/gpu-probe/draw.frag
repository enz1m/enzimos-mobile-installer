#version 450
// every pixel a colour only a correct rasterization gives (the probe checks each one)
layout(location = 0) out vec4 color;
void main() {
    vec2 c = floor(gl_FragCoord.xy);
    color = vec4(c.x / 63.0, c.y / 63.0, mod(c.x + c.y, 2.0), 1.0);
}
