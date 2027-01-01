// The moving thumb in Kyant's LiquidToggle and LiquidSlider samples only
// the solid row and its own track. Provide those inputs in lens coordinates
// so the track and the refraction advance in the same draw.
#version 460 core
precision highp float;
#include <flutter/runtime_effect.glsl>

uniform vec4 uTrack; // width, center of thumb on track, fraction, slider
uniform vec4 uLens;  // half width, half height, press progress, device scale
uniform vec4 uTrackColor;
uniform vec4 uSurface;
uniform vec4 uFill;  // active slider color and pressed white fraction
uniform vec2 uLensToTrack;
out vec4 fragColor;

float trackMask(vec2 p, float width, float height, float soft) {
    float r = min(width, height) * 0.5;
    vec2 d = abs(p) - vec2(width, height) * 0.5 + r;
    float sd = length(max(d, vec2(0.0))) + min(0.0, max(d.x, d.y)) - r;
    return (1.0 - smoothstep(-soft, soft, sd)) * clamp(height / (2.0 * soft), 0.0, 1.0);
}

vec4 textureBilinear(vec2 uv, vec2 size, vec2 invSize) {
    // Match LayerBackdrop's inverse layer transform. Only the lens grows,
    // so sample the stationary track in its own coordinates after refraction.
    vec2 p = (uv - 0.5) * size * uLensToTrack;
    float progress = uLens.z;
    float endScale = mix(0.75, 1.0, uTrack.w);
    vec2 scale = mix(vec2(2.0/3.0, 0.0), vec2(endScale), progress);
    float softness = max(0.5 / uLens.w, 1.7 * 8.0 * (1.0 - progress));
    float height = mix(28.0, 6.0, uTrack.w) * scale.y;
    p.x += uTrack.y * scale.x;
    float width = uTrack.x * scale.x;
    float base = trackMask(p - vec2(width * 0.5, 0.0), width, height, softness);
    vec3 value = mix(uSurface.rgb, uTrackColor.rgb, base);
    if (uTrack.w > 0.5) {
        width *= uTrack.z;
        float fillMask = trackMask(p - vec2(width * 0.5, 0.0), width, height, softness);
        value = mix(value, uFill.rgb, fillMask * clamp(width, 0.0, 1.0));
    }
    return vec4(value, 1.0);
}

#include "kyant_backdrop.glsl"

void main() {
    vec2 p = FlutterFragCoord().xy;
    vec2 halfSize = uLens.xy;
    float progress = uLens.z;
    float radius = halfSize.y;
    float depth = -kyant_sdRoundedRect(p, halfSize, radius);
    float aa = 0.5 / uLens.w;
    float coverage = smoothstep(-aa, aa, depth);
    vec2 lens = mix(vec2(5.0, 10.0), vec2(10.0, 14.0), uTrack.w) * max(progress, 0.001);
    // The shared Kyant sampler expects an image with clamp-to-edge addressing.
    const vec2 origin = vec2(64.0);
    vec3 rgb = kyant_disperse(p + origin, 2.0 * halfSize, halfSize - origin,
        vec4(radius), lens.x, -lens.y, 0.0, 0.5 / origin).rgb;
    vec2 normal = kyant_gradSdRoundedRect(p, halfSize, radius);
    float shadow = 4.0 * progress;
    float shade = 1.0 - smoothstep(-shadow, shadow + 0.001, depth + shadow * normal.y);
    rgb *= 1.0 - 0.15 * shade * progress;
    float sigma = 0.57735 * 0.25 + aa;
    float edge = 1.0 - smoothstep(0.5 - 1.7 * sigma, 0.5 + 1.7 * sigma, depth);
    vec4 light = kyant_ambient(p + halfSize, 2.0 * halfSize, vec4(radius),
        0.78539816, 1.0, vec4(1.0));
    rgb = mix(rgb, light.rgb, 0.5 * edge * light.a * progress);
    fragColor = vec4(mix(rgb, vec3(1.0), uFill.a) * coverage, coverage);
}
