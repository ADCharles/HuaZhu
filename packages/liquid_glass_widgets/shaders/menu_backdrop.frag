// Copyright 2025, Tim Lehmann for whynotmake.it
// Copyright 2026, Sebastian Degenaar for pixel-innovations.com (liquid_glass_widgets)
// SPDX-License-Identifier: MIT
// Retained-sampler variant of lens_content_warp.frag and the backdrop-button
// material in liquid_glass_render.frag (Kyant highlight, Apache-2.0).
#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>
#define LGR_SDF_PAIR_ONLY
#include "sdf.glsl"
#include "render.glsl"

uniform vec2 uTextureSize;
uniform vec4 uBody;       // centre, half extent, in capture-local points
uniform vec4 uSource;
uniform vec4 uGeometry;   // body radius, source radius, blend, device scale
uniform vec4 uOptics;     // displacement, bevel, saturation, light angle
uniform vec4 uTint;
uniform vec4 uShadow;     // offset, sigma, spread
uniform vec4 uShadowColor;
uniform sampler2D uTexture;
out vec4 fragColor;

float joinedDistance(vec3 a, vec3 b) {
    float k = uGeometry.z;
    float span = 3.0 * min(uSource.z, uSource.w);
    if (span >= k) return sceneSDF(a, b, k);
    // The normal flips across the centre of a nascent lens. Use the
    // isotropic union until its rim can carry a directional highlight.
    float seed = smoothUnion(a.x, b.x, span);
    return mix(seed, sceneSDF(a, b, k), smoothstep(k / 3.0, k, span));
}

float menuDistance(vec2 p) {
    vec3 b = sdfRRectGrad(p - uBody.xy, uBody.zw, uGeometry.x);
    if (uSource.z <= 0.0) return b.x;
    vec3 a = sdfRRectGrad(p - uSource.xy, uSource.zw, uGeometry.y);
    return joinedDistance(a, b);
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    vec3 b = sdfRRectGrad(p - uBody.xy, uBody.zw, uGeometry.x);
    float sd = b.x;
    vec2 normal = b.yz;
    float dpr = uGeometry.w;
    if (uSource.z > 0.0) {
        vec3 a = sdfRRectGrad(p - uSource.xy, uSource.zw, uGeometry.y);
        sd = joinedDistance(a, b);
        if (a.x < b.x) normal = a.yz;
        // liquid_glass_geometry_blended.frag uses a 1/3 point central
        // difference. Outside the join the analytic gradient is exact.
        if (abs(a.x - b.x) < uGeometry.z + 2.0 / 3.0 &&
            sd < 1.0 && sd > -uOptics.y) {
            vec2 h = vec2(1.0 / 3.0, 0.0);
            vec2 grad = 1.5 * vec2(menuDistance(p + h.xy) - menuDistance(p - h.xy),
                                   menuDistance(p + h.yx) - menuDistance(p - h.yx));
            float magnitude = length(grad);
            sd /= max(magnitude, 0.85);
            normal = magnitude > 1e-4 ? grad / magnitude : vec2(0.0);
        }
    }
    // Match the native platter edge in liquid_glass_geometry_blended.frag.
    float smoothing = max(1.5, 0.85 * dpr);
    float coverage = smoothstep(-0.5 * smoothing, 0.5 * smoothing, -sd * dpr);
    vec4 outside = vec4(0.0);
    if (coverage < 1.0 && uShadowColor.a > 0.0) {
        float edge = menuDistance(p - uShadow.xy) - uShadow.w;
        float width = max(0.5 / dpr, 1.7 * uShadow.z);
        float alpha = uShadowColor.a * (1.0 - smoothstep(-width, width, edge));
        outside = vec4(uShadowColor.rgb * alpha, alpha);
    }
    if (coverage <= 0.0) {
        fragColor = outside;
        return;
    }

    float d = max(-sd, 0.0);
    float t = clamp(1.0 - d / max(uOptics.y, 1e-3), 0.0, 1.0);
    float profile = (1.0198039 - sqrt(1.04 - t * t)) / 0.8198039;
    vec2 uv = (p + normal * (uOptics.x * profile)) / uTextureSize;
#ifdef LGR_GLES_FLIP_SAMPLE_Y
    uv.y = 1.0 - uv.y;
#endif
    vec4 texel = texture(uTexture, clamp(uv, vec2(0.0), vec2(1.0)));
    // The WebView raster can cover only part of the capture. Keep the
    // uncovered material translucent over the live scene.
    vec3 rgb = applySaturation(texel.rgb / max(texel.a, 1e-5), uOptics.z);
    vec3 body = mix(rgb * texel.a, uTint.rgb, uTint.a);
    float alpha = mix(texel.a, 1.0, uTint.a);

    float stroke = ceil(0.5 * dpr);
    float sigma = 0.57735 * 0.55 * dpr + 0.5;
    float rim = 1.0 - smoothstep(stroke - 1.7 * sigma, stroke + 1.7 * sigma, d * dpr);
    float light = abs(dot(normal, vec2(cos(uOptics.w), sin(uOptics.w))));
    float strength = mix(0.275, 0.47, smoothstep(0.25, 0.75, uTint.g));
    float shine = strength * light * rim;
    alpha += shine * (1.0 - alpha);
    fragColor = mix(outside, vec4(min(body + vec3(shine), vec3(alpha)), alpha), coverage);
}
