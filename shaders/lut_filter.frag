#version 460 core

#include <flutter/runtime_effect.glsl>

// ============================================================================
// Uniforms — 60 floats = 15 vec4
// ============================================================================

uniform vec4 uPack0;   // [0-3]   Size.x, Size.y, Strength, LutSize
uniform vec4 uPack1;   // [4-7]   Temperature, Tint, Exposure, Contrast
uniform vec4 uPack2;   // [8-11]  Highlights, Shadows, Whites, Blacks
uniform vec4 uPack3;   // [12-15] Texture, Clarity, Dehaze, Vibrance
uniform vec4 uPack4;   // [16-19] Saturation, GrainAmount, GrainSize, GrainFreq
uniform vec4 uPack5;   // [20-23] OriginalWidth, HslRedHue, HslRedSat, HslRedLum
uniform vec4 uPack6;   // [24-27] HslOrangeHue, HslOrangeSat, HslOrangeLum, HslYellowHue
uniform vec4 uPack7;   // [28-31] HslYellowSat, HslYellowLum, HslGreenHue, HslGreenSat
uniform vec4 uPack8;   // [32-35] HslGreenLum, HslAquaHue, HslAquaSat, HslAquaLum
uniform vec4 uPack9;   // [36-39] HslBlueHue, HslBlueSat, HslBlueLum, HslPurpleHue
uniform vec4 uPack10;  // [40-43] HslPurpleSat, HslPurpleLum, HslMagentaHue, HslMagentaSat
uniform vec4 uPack11;  // [44-47] HslMagentaLum, CgShadowHue, CgShadowSat, CgShadowLum
uniform vec4 uPack12;  // [48-51] CgMidtoneHue, CgMidtoneSat, CgMidtoneLum, CgHighlightHue
uniform vec4 uPack13;  // [52-55] CgHighlightSat, CgHighlightLum, CgBalance, CgBlending
uniform vec4 uPack14;  // [56-59] SoftFocus, FilmBlur, (reserved), (reserved)

uniform sampler2D uInputImage;
uniform sampler2D uLutTexture;

out vec4 fragColor;

// ============================================================================
// 3D LUT Trilinear Lookup (2D tiled texture)
// ============================================================================

vec3 lutLookup(vec3 color, float lutSize) {
    color = clamp(color, 0.0, 1.0);
    float maxIndex = lutSize - 1.0;
    float tilesPerRow = 512.0 / lutSize;

    float r = color.r * maxIndex;
    float g = color.g * maxIndex;
    float b = color.b * maxIndex;

    float bLow = floor(b);
    float bHigh = min(bLow + 1.0, maxIndex);
    float bFrac = b - bLow;

    float tileRowLow = floor(bLow / tilesPerRow);
    float tileColLow = bLow - tileRowLow * tilesPerRow;
    vec2 uvLow = vec2(
        (tileColLow * lutSize + r + 0.5) / 512.0,
        (tileRowLow * lutSize + g + 0.5) / 512.0
    );
    vec3 colorLow = texture(uLutTexture, uvLow).rgb;

    float tileRowHigh = floor(bHigh / tilesPerRow);
    float tileColHigh = bHigh - tileRowHigh * tilesPerRow;
    vec2 uvHigh = vec2(
        (tileColHigh * lutSize + r + 0.5) / 512.0,
        (tileRowHigh * lutSize + g + 0.5) / 512.0
    );
    vec3 colorHigh = texture(uLutTexture, uvHigh).rgb;

    return mix(colorLow, colorHigh, bFrac);
}

// ============================================================================
// Hash & Noise functions
// ============================================================================

// High-quality hash — no axis-aligned artifacts
float hash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// Value noise with smooth interpolation (spatially correlated)
float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    // Hermite smoothstep for smooth grain edges
    f = f * f * (3.0 - 2.0 * f);

    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));

    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// ============================================================================
// Film Grain — realistic silver-halide emulation
//
// Two-layer approach:
//   Fine grain:  per-pixel hash noise — mimics individual silver halide
//                crystals. Sharp, random, no spatial correlation.
//   Coarse grain: value noise (smooth) — mimics developed grain clumps.
//                Resolution-independent UV for preview/export consistency.
//
// grainSize blends between the two layers:
//   size 0  → nearly all fine grain (sharp, random)
//   size 100 → mostly coarse grain (soft, organic clumps)
//
// Luminance response: bell-curve peaking at midtones (real film behavior).
// Slight per-channel variation for organic color grain.
// ============================================================================

vec3 applyFilmGrain(vec3 color, vec2 fragCoord, float amount, float grainSize, float freq, float origW, vec2 size) {
    if (amount < 0.5) return color;

    float sizeNorm = grainSize / 100.0;

    // --- Subtle image softening at larger grain sizes (Lightroom-like) ---
    // Large grain blends with surrounding pixels for organic feel.
    if (sizeNorm > 0.15) {
        float blurStr = (sizeNorm - 0.15) * 0.06; // max ~0.05 at size=100
        vec2 texel = 1.0 / size;
        vec3 blurred = color * 0.5;
        blurred += texture(uInputImage, fragCoord / size + vec2( texel.x, 0.0)).rgb * 0.125;
        blurred += texture(uInputImage, fragCoord / size + vec2(-texel.x, 0.0)).rgb * 0.125;
        blurred += texture(uInputImage, fragCoord / size + vec2(0.0,  texel.y)).rgb * 0.125;
        blurred += texture(uInputImage, fragCoord / size + vec2(0.0, -texel.y)).rgb * 0.125;
        color = mix(color, blurred, blurStr);
    }

    // --- Resolution-independent grain coordinate ---
    vec2 uv = fragCoord / size;
    float baseScale = mix(500.0, 80.0, sizeNorm);
    vec2 grainCoord = uv * baseScale;
    // Break axis alignment with slight rotation (~17°)
    vec2 rc = vec2(
        grainCoord.x * 0.9563 - grainCoord.y * 0.2924,
        grainCoord.x * 0.2924 + grainCoord.y * 0.9563
    );

    // --- Multi-octave value noise (organic clumps) ---
    float freqMix = freq / 100.0;
    float n1 = valueNoise(rc);
    float n2 = valueNoise(rc * 2.13 + vec2(127.1, 311.7));
    float n3 = valueNoise(rc * 4.37 + vec2(269.5, 183.3));
    float coarse = 0.5 * n1 + 0.3 * n2 + 0.2 * mix(0.5, n3, freqMix);
    coarse = (coarse - 0.5) * 2.0;

    // Triangular distribution via second noise sample
    float coarse2 = valueNoise(rc + vec2(431.0, 157.0));
    coarse = (coarse + (coarse2 - 0.5) * 2.0) * 0.5;

    // --- Per-pixel fine grain (uncorrelated, sharp) ---
    // Use UV-based coordinates scaled to a fixed reference resolution (~800px)
    // so grain density looks identical in preview and export.
    // At preview size (~400px), each pixel maps to ~1 grain cell.
    // At export size (~4000px), ~10 pixels share the same grain cell,
    // so grain remains visible when the exported image is viewed at smaller size.
    float fineRefScale = 800.0;
    vec2 fineCoord = floor(uv * fineRefScale);
    float fine1 = hash(fineCoord + vec2(13.37, 47.53));
    float fine2 = hash(fineCoord + vec2(89.71, 131.97));
    float fine = fine1 + fine2 - 1.0;

    // --- Blend fine + coarse based on grainSize ---
    float grain = mix(fine, coarse, sizeNorm * 0.75);

    // --- Film-like luminance response (Lightroom-matched) ---
    // Real film: grain peaks in midtones, nearly zero in pure black/white.
    // Bell curve: 4*L*(1-L) → 0 at L=0, 1 at L=0.5, 0 at L=1
    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float midtonePeak = 4.0 * lum * (1.0 - lum);  // 0→1→0
    // Steeper falloff at extremes: pow raises the curve, shrinking tails
    float lumWeight = pow(midtonePeak, 0.7) * 0.85 + 0.15;

    // --- Amplitude ---
    float amplitude = (amount / 100.0) * 0.25;

    // --- Subtle per-channel variation (organic color grain) ---
    float grainR = grain;
    float grainG = grain + (hash(fineCoord + vec2(571.0, 293.0)) - 0.5) * 0.16;
    float grainB = grain + (hash(fineCoord + vec2(317.0, 631.0)) - 0.5) * 0.16;

    float amp = amplitude * lumWeight;
    return clamp(color + vec3(grainR, grainG, grainB) * amp, 0.0, 1.0);
}

// ============================================================================
// Soft Focus (dreamy glow / 몽글몽글 효과)
// ============================================================================

vec3 applySoftFocus(vec3 color, vec2 fragCoord, vec2 size, float amount, float lutSize, float strength) {
    if (amount < 0.001) return color;

    vec2 uv = fragCoord / size;

    // Blur radius: proportional to image size (amount 0.5 → ~1.5% of shorter side)
    float radius = amount * min(size.x, size.y) * 0.03;

    // 13-tap hexagonal disc blur of input texture (unrolled for SkSL compatibility)
    // Ring 1: 6 taps at radius*0.5 (0°, 60°, 120°, 180°, 240°, 300°)
    // Ring 2: 6 taps at radius*1.0 (30°, 90°, 150°, 210°, 270°, 330°)
    vec2 rs = radius / size;

    vec3 blur = texture(uInputImage, uv).rgb;  // center tap
    // Ring 1 (r=0.5)
    blur += texture(uInputImage, uv + vec2( 0.500,  0.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.250,  0.433) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.250,  0.433) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.500,  0.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.250, -0.433) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.250, -0.433) * rs).rgb;
    // Ring 2 (r=1.0)
    blur += texture(uInputImage, uv + vec2( 0.866,  0.500) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.000,  1.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.866,  0.500) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.866, -0.500) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.000, -1.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.866, -0.500) * rs).rgb;
    blur /= 13.0;

    // Apply LUT to blurred input for color-matched glow
    if (strength > 0.001 && lutSize > 0.0) {
        vec3 blurLut = lutLookup(blur, lutSize);
        blur = mix(blur, blurLut, strength);
    }

    // Soft blend: mix sharp and blurred (main "몽글몽글" softness)
    float softMix = amount * 0.6;
    vec3 result = mix(color, blur, softMix);

    // Screen blend: bright areas glow outward (dreamy highlight bloom)
    float glowMix = amount * 0.5;
    vec3 screenBlend = 1.0 - (1.0 - color) * (1.0 - blur);
    result = mix(result, screenBlend, glowMix);

    return result;
}

// ============================================================================
// Film Blur — pure softness without glow (film-like texture smoothing)
//
// Unlike soft focus (blur + screen blend glow), this just smooths the image
// to mimic the organic softness of analog film lenses and emulsion.
// Uses the same 13-tap hexagonal disc kernel but with pure linear mix.
// ============================================================================

vec3 applyFilmBlur(vec3 color, vec2 fragCoord, vec2 size, float amount) {
    if (amount < 0.001) return color;

    vec2 uv = fragCoord / size;

    // Blur radius: amount 0→1 maps to 0→~2% of shorter side
    float radius = amount * min(size.x, size.y) * 0.02;
    vec2 rs = radius / size;

    // 13-tap hexagonal disc blur
    vec3 blur = texture(uInputImage, uv).rgb;
    // Ring 1 (r=0.5)
    blur += texture(uInputImage, uv + vec2( 0.500,  0.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.250,  0.433) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.250,  0.433) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.500,  0.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.250, -0.433) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.250, -0.433) * rs).rgb;
    // Ring 2 (r=1.0)
    blur += texture(uInputImage, uv + vec2( 0.866,  0.500) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.000,  1.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.866,  0.500) * rs).rgb;
    blur += texture(uInputImage, uv + vec2(-0.866, -0.500) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.000, -1.000) * rs).rgb;
    blur += texture(uInputImage, uv + vec2( 0.866, -0.500) * rs).rgb;
    blur /= 13.0;

    // Pure linear mix — no screen blend, no glow, just softness
    return mix(color, blur, amount);
}

// ============================================================================
// HSL Color Space Conversion
// ============================================================================

vec3 rgb2hsl(vec3 c) {
    float cmax = max(max(c.r, c.g), c.b);
    float cmin = min(min(c.r, c.g), c.b);
    float delta = cmax - cmin;

    float l = (cmax + cmin) * 0.5;
    float s = 0.0;
    float h = 0.0;

    if (delta > 0.001) {
        s = (l < 0.5) ? delta / (cmax + cmin) : delta / (2.0 - cmax - cmin);

        if (cmax == c.r) {
            h = mod((c.g - c.b) / delta, 6.0);
        } else if (cmax == c.g) {
            h = (c.b - c.r) / delta + 2.0;
        } else {
            h = (c.r - c.g) / delta + 4.0;
        }
        h /= 6.0;
        if (h < 0.0) h += 1.0;
    }

    return vec3(h, s, l);
}

float hue2rgb(float p, float q, float t) {
    if (t < 0.0) t += 1.0;
    if (t > 1.0) t -= 1.0;
    if (t < 1.0/6.0) return p + (q - p) * 6.0 * t;
    if (t < 1.0/2.0) return q;
    if (t < 2.0/3.0) return p + (q - p) * (2.0/3.0 - t) * 6.0;
    return p;
}

vec3 hsl2rgb(vec3 hsl) {
    float h = hsl.x;
    float s = hsl.y;
    float l = hsl.z;

    if (s < 0.001) return vec3(l);

    float q = (l < 0.5) ? l * (1.0 + s) : l + s - l * s;
    float p = 2.0 * l - q;

    return vec3(
        hue2rgb(p, q, h + 1.0/3.0),
        hue2rgb(p, q, h),
        hue2rgb(p, q, h - 1.0/3.0)
    );
}

// ============================================================================
// Gamut-safe luminance adjustment
// ============================================================================

// Reconstruct RGB from adjusted luminance while preserving chrominance.
// When channels would clip [0,1], saturation is softly reduced instead
// of hard-clamping — this prevents color washout at extreme settings.
vec3 lumAdjust(vec3 c, float oldLum, float newLum) {
    vec3 chroma = c - oldLum;
    vec3 result = vec3(newLum) + chroma;

    float maxC = max(max(result.r, result.g), result.b);
    float minC = min(min(result.r, result.g), result.b);

    float chromaScale = 1.0;
    if (maxC > 1.0 && newLum < 1.0)
        chromaScale = min(chromaScale, (1.0 - newLum) / (maxC - newLum));
    if (minC < 0.0 && newLum > 0.0)
        chromaScale = min(chromaScale, newLum / (newLum - minC));

    return vec3(newLum) + chroma * max(chromaScale, 0.0);
}

// ============================================================================
// Basic Adjustments (Lightroom-style)
// ============================================================================

vec3 applyExposure(vec3 c, float exposure) {
    return c * pow(2.0, exposure);
}

vec3 applyContrast(vec3 c, float contrast) {
    return (c - 0.5) * contrast + 0.5;
}

// Lightroom-style parametric tone curve for Highlights/Shadows/Whites/Blacks.
//
// Computes a luminance delta via soft masks, then reconstructs colour using:
//   - Ratio scaling (newLum/oldLum) for bright areas — preserves saturation perfectly
//   - Additive chroma preservation for dark areas — avoids colour amplification
//   - Smooth blend in between

vec3 applyHighlightsShadows(vec3 c, float highlights, float shadows, float whites, float blacks) {
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));

    // Parametric tone masks — soft, overlapping regions
    float hiMask = pow(smoothstep(0.33, 1.0, lum), 1.5);
    float shMask = pow(1.0 - smoothstep(0.0, 0.67, lum), 1.5);
    float whMask = pow(smoothstep(0.67, 1.0, lum), 2.5);
    float blMask = pow(1.0 - smoothstep(0.0, 0.33, lum), 2.5);

    // Combined luminance delta (UI range -0.5..0.5, scaled for visible effect)
    float lumDelta = highlights * hiMask * 2.0
                   + shadows   * shMask * 2.0
                   + whites    * whMask * 1.5
                   + blacks    * blMask * 1.5;

    if (abs(lumDelta) < 0.0005) return c;

    float newLum = clamp(lum + lumDelta, 0.0, 1.0);

    // Blend ratio-based (bright, preserves saturation) ↔ additive chroma (dark, safe)
    float blend = smoothstep(0.05, 0.35, lum);

    vec3 ratioResult = c * (newLum / max(lum, 0.001));
    vec3 chromaResult = vec3(newLum) + (c - lum);

    c = mix(chromaResult, ratioResult, blend);

    return clamp(c, 0.0, 1.0);
}

vec3 applyTexture(vec3 c, float amount) {
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float midtoneMask = 4.0 * lum * (1.0 - lum);
    float detail = (lum - 0.5) * 2.0;
    float newLum = clamp(lum + detail * amount * 0.3 * midtoneMask, 0.0, 1.0);
    return lumAdjust(c, lum, newLum);
}

vec3 applyClarity(vec3 c, float amount) {
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float midtoneMask = smoothstep(0.0, 0.25, lum) * smoothstep(1.0, 0.75, lum);
    float newLum = clamp((lum - 0.5) * (1.0 + amount * 1.5 * midtoneMask) + 0.5, 0.0, 1.0);
    return lumAdjust(c, lum, newLum);
}

vec3 applyDehaze(vec3 c, float amount) {
    // Dark channel prior: minRGB estimates haze density
    float darkCh = min(min(c.r, c.g), c.b);

    // Transmission: hazy pixels (high darkCh) have low transmission
    float t = 1.0 - 0.9 * darkCh;
    t = clamp(t, 0.15, 1.0);

    // Scene recovery: J = (I - A) / t + A  (A = atmospheric light ≈ white)
    vec3 recovered = (c - 1.0) / t + 1.0;

    // Blend original → recovered by amount
    c = mix(c, recovered, clamp(amount, 0.0, 1.0));

    // Negative dehaze: add haze (mix toward bright fog)
    if (amount < 0.0) {
        vec3 foggy = mix(c, vec3(0.88, 0.88, 0.92), darkCh);
        c = mix(c, foggy, -amount);
    }

    // Boost saturation slightly (haze desaturates)
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = mix(vec3(lum), c, 1.0 + amount * 0.2);

    return c;
}

vec3 applyVibrance(vec3 c, float amount) {
    float maxC = max(max(c.r, c.g), c.b);
    float minC = min(min(c.r, c.g), c.b);
    float currentSat = (maxC > 0.001) ? (maxC - minC) / maxC : 0.0;
    float vibranceFactor = amount * (1.0 - currentSat);
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    return mix(vec3(lum), c, 1.0 + vibranceFactor);
}

vec3 applySaturation(vec3 c, float sat) {
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    return mix(vec3(l), c, sat);
}

vec3 applyTemperatureTint(vec3 c, float temp, float tint) {
    c.r += temp * 0.1;
    c.b -= temp * 0.1;
    c.g -= tint * 0.1;
    return c;
}

// ============================================================================
// Per-Color HSL Adjustment (8 colors) — Lightroom-style
//
// Adjacent-pair interpolation: for any hue, only the two nearest color
// channels contribute, with weights that always sum to 1.0.
// This prevents accumulation artifacts and ensures smooth transitions.
// ============================================================================

vec3 applyPerColorHSL(
    vec3 c, vec2 coord,
    vec3 hslRed, vec3 hslOrange, vec3 hslYellow, vec3 hslGreen,
    vec3 hslAqua, vec3 hslBlue, vec3 hslPurple, vec3 hslMagenta
) {
    vec3 hsl = rgb2hsl(c);
    float sat = hsl.y;

    // Skip very desaturated pixels — HSL hue is unreliable near gray
    if (sat < 0.02) return c;

    float hDeg = hsl.x * 360.0;
    if (hDeg >= 360.0) hDeg -= 360.0;

    // 8 color centers (degrees):
    // Red=0, Orange=30, Yellow=60, Green=120,
    // Aqua=180, Blue=240, Purple=270, Magenta=330

    // Find the two adjacent color channels and compute blend weight
    vec3 adjLo, adjHi;
    float blend;

    if (hDeg < 30.0) {
        adjLo = hslRed;     adjHi = hslOrange;
        blend = hDeg / 30.0;
    } else if (hDeg < 60.0) {
        adjLo = hslOrange;  adjHi = hslYellow;
        blend = (hDeg - 30.0) / 30.0;
    } else if (hDeg < 120.0) {
        adjLo = hslYellow;  adjHi = hslGreen;
        blend = (hDeg - 60.0) / 60.0;
    } else if (hDeg < 180.0) {
        adjLo = hslGreen;   adjHi = hslAqua;
        blend = (hDeg - 120.0) / 60.0;
    } else if (hDeg < 240.0) {
        adjLo = hslAqua;    adjHi = hslBlue;
        blend = (hDeg - 180.0) / 60.0;
    } else if (hDeg < 270.0) {
        adjLo = hslBlue;    adjHi = hslPurple;
        blend = (hDeg - 240.0) / 30.0;
    } else if (hDeg < 330.0) {
        adjLo = hslPurple;  adjHi = hslMagenta;
        blend = (hDeg - 270.0) / 60.0;
    } else {
        adjLo = hslMagenta; adjHi = hslRed;
        blend = (hDeg - 330.0) / 30.0;
    }

    // Smoothstep for even smoother transitions at segment boundaries
    blend = blend * blend * (3.0 - 2.0 * blend);

    // Weighted adjustment from the two adjacent colors
    vec3 shift = mix(adjLo, adjHi, blend);

    // Apply hue shift (additive on hue angle)
    hsl.x = fract(hsl.x + shift.x);

    // Apply saturation — multiplicative for natural Lightroom-like behavior
    // shift.y range: -0.5 to +0.5 → multiplier: 0.0 to 2.0
    hsl.y = clamp(hsl.y * (1.0 + shift.y * 2.0), 0.0, 1.0);

    // Apply luminance shift
    hsl.z = clamp(hsl.z + shift.z, 0.0, 1.0);

    vec3 result = hsl2rgb(hsl);

    // --- Post-HSL de-banding ---
    // 8-bit input creates plateaus of identical pixel values in smooth
    // gradients (sky). HSL luminance shift preserves these plateaus.
    // Apply triangular-distribution noise in luminance domain AFTER the
    // shift to break up the resulting staircase pattern.
    // Triangular distribution: most noise near zero, natural appearance.
    // ±4/255 range — ~1.5% of a level, below perceptual threshold.
    float dbA = hash(coord + vec2(431.0, 157.0));
    float dbB = hash(coord + vec2(283.0, 419.0));
    float triLumNoise = (dbA + dbB - 1.0) * 4.0 / 255.0;
    float rLum = dot(result, vec3(0.2126, 0.7152, 0.0722));
    float ditheredLum = clamp(rLum + triLumNoise, 0.0, 1.0);
    result = lumAdjust(result, rLum, ditheredLum);

    // Smooth blend by original saturation — protect near-gray pixels
    // from hue instability artifacts in the RGB↔HSL roundtrip
    float weight = smoothstep(0.02, 0.15, sat);
    return mix(c, result, weight);
}

// ============================================================================
// Color Grading (Shadows / Midtones / Highlights)
// ============================================================================

vec3 applyColorGrading(
    vec3 c,
    float shadowHue, float shadowSat, float shadowLum,
    float midtoneHue, float midtoneSat, float midtoneLum,
    float highlightHue, float highlightSat, float highlightLum,
    float balance, float blending
) {
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float origLum = lum;

    // === Lightroom-style Zone Masks (power-curve model) ===
    //
    // balance (-0.5..+0.5):
    //   Warps luminance to shift the shadow/highlight boundary.
    //   Negative → more pixels treated as shadows.
    //   Positive → more pixels treated as highlights.
    //
    // blending (0..1, default 0.5):
    //   Controls shadow/highlight zone reach via mask falloff gamma.
    //   0 → steep falloff, only extreme darks/brights affected, wide midtones.
    //   1 → gentle falloff, shadow/highlight zones extend into midtones.

    // Warp luminance for balance control
    float balPow = exp2(-balance * 4.0);
    float wLum = pow(max(lum, 0.0001), balPow);

    // Falloff gamma: steep at blend=0, gentle at blend=1
    float gamma = mix(4.0, 1.2, blending);

    float shadowMask    = pow(1.0 - wLum, gamma);
    float highlightMask = pow(wLum, gamma);
    float midtoneMask   = max(1.0 - shadowMask - highlightMask, 0.0);

    // === Luminance-Preserving Tinting ===
    //
    // For each zone: extract the pure chrominance direction of the target
    // hue (the color minus its luminance component), then blend it in
    // scaled by saturation and zone mask. This shifts only chroma, not
    // brightness. After all tinting, restore the original luminance with
    // lumAdjust for gamut-safe color preservation.

    vec3 result = c;

    if (shadowSat > 0.001) {
        vec3 tint = hsl2rgb(vec3(shadowHue, 1.0, 0.5));
        vec3 chromaDir = tint - dot(tint, vec3(0.2126, 0.7152, 0.0722));
        result += chromaDir * shadowSat * shadowMask * 0.8;
    }
    if (midtoneSat > 0.001) {
        vec3 tint = hsl2rgb(vec3(midtoneHue, 1.0, 0.5));
        vec3 chromaDir = tint - dot(tint, vec3(0.2126, 0.7152, 0.0722));
        result += chromaDir * midtoneSat * midtoneMask * 0.8;
    }
    if (highlightSat > 0.001) {
        vec3 tint = hsl2rgb(vec3(highlightHue, 1.0, 0.5));
        vec3 chromaDir = tint - dot(tint, vec3(0.2126, 0.7152, 0.0722));
        result += chromaDir * highlightSat * highlightMask * 0.8;
    }

    // Restore original luminance after tinting (colour shift only)
    float tintedLum = dot(result, vec3(0.2126, 0.7152, 0.0722));
    result = lumAdjust(result, tintedLum, origLum);

    // === Per-Zone Luminance Shift (gamut-safe) ===
    float lumDelta = shadowLum * shadowMask
                   + midtoneLum * midtoneMask
                   + highlightLum * highlightMask;
    if (abs(lumDelta) > 0.001) {
        float targetLum = clamp(origLum + lumDelta, 0.0, 1.0);
        result = lumAdjust(result, origLum, targetLum);
    }

    return clamp(result, 0.0, 1.0);
}

// ============================================================================
// Main
// ============================================================================

void main() {
    // === Unpack uniforms ===
    vec2  uSize         = uPack0.xy;
    float uStrength     = uPack0.z;
    float uLutSize      = uPack0.w;

    float uTemperature  = uPack1.x;
    float uTint         = uPack1.y;
    float uExposure     = uPack1.z;
    float uContrast     = uPack1.w;

    float uHighlights   = uPack2.x;
    float uShadows      = uPack2.y;
    float uWhites       = uPack2.z;
    float uBlacks       = uPack2.w;

    float uTexture      = uPack3.x;
    float uClarity      = uPack3.y;
    float uDehaze       = uPack3.z;
    float uVibrance     = uPack3.w;

    float uSaturation   = uPack4.x;
    float uGrainAmount  = uPack4.y;
    float uGrainSize    = uPack4.z;
    float uGrainFreq    = uPack4.w;

    float uOriginalWidth = uPack5.x;

    // HSL per-color (hue, sat, lum triplets)
    vec3 hslRed     = vec3(uPack5.y, uPack5.z, uPack5.w);
    vec3 hslOrange  = vec3(uPack6.x, uPack6.y, uPack6.z);
    vec3 hslYellow  = vec3(uPack6.w, uPack7.x, uPack7.y);
    vec3 hslGreen   = vec3(uPack7.z, uPack7.w, uPack8.x);
    vec3 hslAqua    = vec3(uPack8.y, uPack8.z, uPack8.w);
    vec3 hslBlue    = vec3(uPack9.x, uPack9.y, uPack9.z);
    vec3 hslPurple  = vec3(uPack9.w, uPack10.x, uPack10.y);
    vec3 hslMagenta = vec3(uPack10.z, uPack10.w, uPack11.x);

    // Color grading
    float cgShadowHue   = uPack11.y;
    float cgShadowSat   = uPack11.z;
    float cgShadowLum   = uPack11.w;
    float cgMidtoneHue  = uPack12.x;
    float cgMidtoneSat  = uPack12.y;
    float cgMidtoneLum  = uPack12.z;
    float cgHighlightHue = uPack12.w;
    float cgHighlightSat = uPack13.x;
    float cgHighlightLum = uPack13.y;
    float cgBalance     = uPack13.z;
    float cgBlending    = uPack13.w;

    float uSoftFocus    = uPack14.x;
    float uFilmBlur     = uPack14.y;

    vec2 fragCoord = FlutterFragCoord().xy;
    vec2 uv = fragCoord / uSize;

    vec4 srcColor = texture(uInputImage, uv);
    float alpha = srcColor.a;

    // --- Input de-banding (triangular noise, ±3/255 per channel) ---
    // 8-bit JPEG has only 256 levels. LUT processing amplifies quantisation
    // steps into visible banding in smooth gradients (sky, walls).
    // Triangular-distributed noise (two hashes averaged) concentrates energy
    // near zero while reaching ±3/255 at the tails — effectively breaks up
    // banding without introducing visible noise.
    float dbR1 = hash(fragCoord + vec2(113.0, 271.0));
    float dbR2 = hash(fragCoord + vec2(213.0, 371.0));
    float dbG1 = hash(fragCoord + vec2(337.0, 89.0));
    float dbG2 = hash(fragCoord + vec2(437.0, 189.0));
    float dbB1 = hash(fragCoord + vec2(53.0, 193.0));
    float dbB2 = hash(fragCoord + vec2(153.0, 293.0));
    vec3 deband = vec3(dbR1 + dbR2 - 1.0, dbG1 + dbG2 - 1.0, dbB1 + dbB2 - 1.0);
    vec3 original = clamp(srcColor.rgb + deband * 3.0 / 255.0, 0.0, 1.0);

    vec3 color = original;

    // === LUT Filter ===
    if (uStrength > 0.001 && uLutSize > 0.0) {
        vec3 lutColor = lutLookup(original, uLutSize);
        color = mix(original, lutColor, uStrength);

        // --- Post-LUT de-banding ---
        // The LUT lookup introduces its own quantisation on top of 8-bit input.
        // Smooth gradients (sky) get mapped to discrete colour steps.
        // Per-channel triangular dither (±2/255) breaks these steps without
        // visible noise. Must happen before basic adjustments which amplify banding.
        float plR1 = hash(fragCoord + vec2(71.0, 347.0));
        float plR2 = hash(fragCoord + vec2(173.0, 449.0));
        float plG1 = hash(fragCoord + vec2(251.0, 127.0));
        float plG2 = hash(fragCoord + vec2(353.0, 229.0));
        float plB1 = hash(fragCoord + vec2(419.0, 67.0));
        float plB2 = hash(fragCoord + vec2(521.0, 169.0));
        color.r += (plR1 + plR2 - 1.0) * 2.0 / 255.0;
        color.g += (plG1 + plG2 - 1.0) * 2.0 / 255.0;
        color.b += (plB1 + plB2 - 1.0) * 2.0 / 255.0;
        color = clamp(color, 0.0, 1.0);
    }

    // === Film Blur (pure softness, no glow) ===
    if (uFilmBlur > 0.001) {
        color = applyFilmBlur(color, fragCoord, uSize, uFilmBlur);
    }

    // === Basic Adjustments (Lightroom order) ===
    if (uTemperature != 0.0 || uTint != 0.0)
        color = applyTemperatureTint(color, uTemperature, uTint);
    if (uExposure != 0.0)
        color = applyExposure(color, uExposure);
    if (uContrast != 1.0)
        color = applyContrast(color, uContrast);
    if (uHighlights != 0.0 || uShadows != 0.0 || uWhites != 0.0 || uBlacks != 0.0)
        color = applyHighlightsShadows(color, uHighlights, uShadows, uWhites, uBlacks);
    if (uTexture != 0.0)
        color = applyTexture(color, uTexture);
    if (uClarity != 0.0)
        color = applyClarity(color, uClarity);
    if (uDehaze != 0.0)
        color = applyDehaze(color, uDehaze);
    if (uVibrance != 0.0)
        color = applyVibrance(color, uVibrance);
    if (uSaturation != 1.0)
        color = applySaturation(color, uSaturation);

    // === Per-Color HSL ===
    bool hasHsl = (hslRed != vec3(0.0) || hslOrange != vec3(0.0) ||
                   hslYellow != vec3(0.0) || hslGreen != vec3(0.0) ||
                   hslAqua != vec3(0.0) || hslBlue != vec3(0.0) ||
                   hslPurple != vec3(0.0) || hslMagenta != vec3(0.0));
    if (hasHsl) {
        color = applyPerColorHSL(color, fragCoord,
            hslRed, hslOrange, hslYellow, hslGreen,
            hslAqua, hslBlue, hslPurple, hslMagenta);
    }

    // === Color Grading ===
    bool hasCg = (cgShadowSat > 0.001 || cgMidtoneSat > 0.001 || cgHighlightSat > 0.001 ||
                  cgShadowLum != 0.0 || cgMidtoneLum != 0.0 || cgHighlightLum != 0.0);
    if (hasCg) {
        color = applyColorGrading(color,
            cgShadowHue, cgShadowSat, cgShadowLum,
            cgMidtoneHue, cgMidtoneSat, cgMidtoneLum,
            cgHighlightHue, cgHighlightSat, cgHighlightLum,
            cgBalance, cgBlending);
    }

    color = clamp(color, 0.0, 1.0);

    // === Soft Focus (dreamy glow) ===
    if (uSoftFocus > 0.001) {
        color = applySoftFocus(color, fragCoord, uSize, uSoftFocus, uLutSize, uStrength);
    }

    // === Film Grain ===
    if (uGrainAmount > 0.5) {
        color = applyFilmGrain(color, fragCoord, uGrainAmount, uGrainSize, uGrainFreq, uOriginalWidth, uSize);
    }

    // Per-channel independent triangular dithering (±1.5/255)
    // Each channel gets its own dither to break both luminance AND
    // chrominance banding (e.g. blue sky where R/G/B step at different rates)
    float dr1 = hash(fragCoord);
    float dr2 = hash(fragCoord + vec2(17.0, 59.0));
    float dg1 = hash(fragCoord + vec2(97.0, 43.0));
    float dg2 = hash(fragCoord + vec2(151.0, 223.0));
    float db1 = hash(fragCoord + vec2(233.0, 179.0));
    float db2 = hash(fragCoord + vec2(307.0, 311.0));
    color.r += (dr1 + dr2 - 1.0) * 1.5 / 255.0;
    color.g += (dg1 + dg2 - 1.0) * 1.5 / 255.0;
    color.b += (db1 + db2 - 1.0) * 1.5 / 255.0;
    color = clamp(color, 0.0, 1.0);

    fragColor = vec4(color, alpha);
}
