const header = `#version 300 es
precision highp float;
`;
const scene = `layout(std140) uniform SceneUBO {
  mat4 viewProjection;
  vec3 eye;
  float roughness;
  vec3 fogColor;
  float density;
} scene;
`;

const pbr = {
  name: "PBR + Fog + SceneUBO", stage: "fragment", defines: "USE_FOG=1", tab: "wgsl",
  vertex: header + scene + `layout(location = 0) in vec3 position;
in vec3 normal;
in vec2 texcoord;
out vec3 world;
out vec3 surfaceNormal;
out vec2 uv;

void main() {
  world = position;
  surfaceNormal = normal;
  uv = texcoord;
  gl_Position = scene.viewProjection * vec4(position, 1.0);
}`,
  fragment: header + scene + `uniform sampler2D albedo;
in vec3 world;
in vec3 surfaceNormal;
in vec2 uv;
out vec4 color;

vec3 aces(vec3 x) {
  return clamp((x * (2.51 * x + 0.03)) /
               (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
  vec3 base = texture(albedo, uv).rgb;
  vec3 n = normalize(surfaceNormal);
  vec3 v = normalize(scene.eye - world);
  vec3 l = normalize(vec3(0.4, 0.8, 0.2));
  vec3 h = normalize(v + l);
  float nv = max(dot(n, v), 0.001);
  float nl = max(dot(n, l), 0.001);
  float nh = max(dot(n, h), 0.0);
  float r = clamp(scene.roughness, 0.05, 1.0);
  float a2 = r * r * r * r;
  float denom = nh * nh * (a2 - 1.0) + 1.0;
  float d = a2 / (3.14159 * denom * denom);
  float k = (r + 1.0) * (r + 1.0) / 8.0;
  float g = nv * nl / ((nv * (1.0 - k) + k) * (nl * (1.0 - k) + k));
  float f = 0.04 + 0.96 * pow(1.0 - max(dot(v, h), 0.0), 5.0);
  vec3 lit = nl * ((1.0 - f) * base / 3.14159 + vec3(d * g * f / (4.0 * nl * nv)));
#ifdef USE_FOG
  float fog = 1.0 - exp(-length(scene.eye - world) * scene.density);
  lit = mix(lit, scene.fogColor, clamp(fog, 0.0, 1.0));
#endif
  color = vec4(aces(lit), 1.0);
}`,
};

const complex = {
  name: "ComplexPbrUBO (320B Nested std140)", stage: "vertex", tab: "layout",
  vertex: header + `struct Warp { mat2x3 transform; float gain; };
struct Light { Warp warp; mat3 basis; vec3 tint; float exposure; };

layout(std140) uniform ComplexPbrUBO {
  Light lights[2];
  float weights[3];
  mat3x2 projection;
} scene;

in vec2 uv;

void main() {
  vec3 sum = vec3(0.0);
  for (int i = 0; i < 2; i++) {
    Light light = scene.lights[i];
    sum += light.basis * (light.warp.transform * uv) * light.warp.gain
         + light.tint * light.exposure * scene.weights[i];
  }
  gl_Position = vec4(scene.projection * sum, scene.weights[2], 1.0);
}`,
  fragment: header + `out vec4 color;
void main() { color = vec4(1.0); }`,
};

const linker = {
  name: "Vertex + Fragment Linker", stage: "vertex", tab: "link",
  vertex: header + `in vec3 position;
flat out int material;
centroid out vec2 uv;
invariant uv;

void main() {
  material = gl_InstanceID;
  uv = position.xy;
  gl_Position = vec4(position, 1.0);
}`,
  fragment: header + `flat in int material;
centroid in vec2 uv;
out vec4 color;

void main() {
  color = vec4(uv, float(material), 1.0);
}`,
};

const raymarch = {
  name: "Raymarching SDF", stage: "fragment", tab: "wgsl",
  vertex: header + `in vec3 position;
out vec3 rayDir;
void main() {
  rayDir = position;
  gl_Position = vec4(position, 1.0);
}`,
  fragment: header + `in vec3 rayDir;
uniform vec3 eye;
out vec4 color;

float field(vec3 p) {
  return min(length(p) - 1.0, p.y + 1.25);
}

void main() {
  vec3 direction = normalize(rayDir);
  float travel = 0.0;
  for (int i = 0; i < 64; i++) {
    float distance = field(eye + direction * travel);
    if (distance < 0.001 || travel > 50.0) { break; }
    travel += distance;
  }
  vec3 position = eye + direction * travel;
  vec2 stepSize = vec2(0.001, 0.0);
  vec3 normal = normalize(vec3(
    field(position + stepSize.xyy) - field(position - stepSize.xyy),
    field(position + stepSize.yxy) - field(position - stepSize.yxy),
    field(position + stepSize.yyx) - field(position - stepSize.yyx)
  ));
  color = vec4(travel > 50.0 ? vec3(0.0) : normal * 0.5 + 0.5, 1.0);
}`,
};

const bugs = {
  name: "Bug Catcher (6 Errors)", stage: "fragment", tab: "diagnostics",
  vertex: complex.vertex,
  fragment: header + `out vec4 color;

void main() {
  float exposure = 1;
  vec2 uv = vec3(0.0);
  vec3 tint = vec3(1.0);
  tint.xx = vec2(0.5);
  bool enabled = 1.0;
  int layer = 2.5;
  color = vec3(exposure);
}`,
};

export const presets = [pbr, complex, linker, raymarch, bugs];
