#!/usr/bin/env python3
"""
Film stock simulation LUT generator.
Generates 64x64x64 .cube LUT files that simulate popular film stocks.
"""
import os
import math

LUT_SIZE = 64


def clamp(v, lo=0.0, hi=1.0):
    return max(lo, min(hi, v))


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(edge0, edge1, x):
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3 - 2 * t)


def apply_curve(x, shadows, midtones, highlights):
    """Apply tonal curve using shadow/mid/highlight control points."""
    if x < 0.25:
        t = x / 0.25
        return lerp(shadows[0], shadows[1], t)
    elif x < 0.5:
        t = (x - 0.25) / 0.25
        return lerp(shadows[1], midtones, t)
    elif x < 0.75:
        t = (x - 0.5) / 0.25
        return lerp(midtones, highlights[0], t)
    else:
        t = (x - 0.75) / 0.25
        return lerp(highlights[0], highlights[1], t)


def rgb_to_hsl(r, g, b):
    mx = max(r, g, b)
    mn = min(r, g, b)
    l = (mx + mn) / 2.0
    if mx == mn:
        h = s = 0.0
    else:
        d = mx - mn
        s = d / (2.0 - mx - mn) if l > 0.5 else d / (mx + mn)
        if mx == r:
            h = (g - b) / d + (6 if g < b else 0)
        elif mx == g:
            h = (b - r) / d + 2
        else:
            h = (r - g) / d + 4
        h /= 6.0
    return h, s, l


def hsl_to_rgb(h, s, l):
    if s == 0:
        return l, l, l

    def hue2rgb(p, q, t):
        if t < 0: t += 1
        if t > 1: t -= 1
        if t < 1/6: return p + (q - p) * 6 * t
        if t < 1/2: return q
        if t < 2/3: return p + (q - p) * (2/3 - t) * 6
        return p

    q = l * (1 + s) if l < 0.5 else l + s - l * s
    p = 2 * l - q
    return hue2rgb(p, q, h + 1/3), hue2rgb(p, q, h), hue2rgb(p, q, h - 1/3)


def adjust_saturation(r, g, b, amount):
    """amount: 1.0 = no change, >1 = more saturated."""
    gray = 0.2126 * r + 0.7152 * g + 0.0722 * b
    return (
        clamp(gray + (r - gray) * amount),
        clamp(gray + (g - gray) * amount),
        clamp(gray + (b - gray) * amount),
    )


def adjust_temperature(r, g, b, temp):
    """temp: positive = warmer (more red/yellow), negative = cooler (more blue)."""
    r = clamp(r + temp * 0.06)
    b = clamp(b - temp * 0.06)
    return r, g, b


def lift_gamma_gain(r, g, b, lift=(0,0,0), gamma=(1,1,1), gain=(1,1,1)):
    """Color grading with lift/gamma/gain per channel."""
    def lgg(x, l, g, gn):
        x = x * gn + l
        x = clamp(x)
        if g != 1.0 and x > 0:
            x = pow(x, 1.0 / g)
        return clamp(x)
    return lgg(r, lift[0], gamma[0], gain[0]), lgg(g, lift[1], gamma[1], gain[1]), lgg(b, lift[2], gamma[2], gain[2])


def fade_blacks(r, g, b, amount):
    """Lift black point (faded/matte look)."""
    return (
        clamp(r + amount * (1 - r) * 0.5 + amount * 0.5 * 0.1),
        clamp(g + amount * (1 - g) * 0.5 * 0.1 + amount * 0.02),
        clamp(b + amount * (1 - b) * 0.5 * 0.1 + amount * 0.02),
    )


# ─── Film Stock Definitions ───


def kodak_colorplus_200(r, g, b):
    """Kodak ColorPlus 200: Warm, slightly faded, good skin tones, classic consumer film."""
    # Subtle warm temperature shift
    r, g, b = adjust_temperature(r, g, b, 0.25)

    # Lift/gamma/gain - warm shadows, gentle golden midtones
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.02, 0.01, -0.005),
        gamma=(0.96, 0.97, 1.03),
        gain=(1.03, 1.0, 0.96))

    # Slightly faded blacks
    r = clamp(r * 0.94 + 0.04)
    g = clamp(g * 0.95 + 0.03)
    b = clamp(b * 0.95 + 0.025)

    # Gentle S-curve for contrast
    r = clamp(0.5 + (r - 0.5) * 1.1)
    g = clamp(0.5 + (g - 0.5) * 1.05)
    b = clamp(0.5 + (b - 0.5) * 1.0)

    # Moderate saturation
    r, g, b = adjust_saturation(r, g, b, 1.08)

    # Warm highlight rolloff
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    if lum > 0.7:
        t = smoothstep(0.7, 1.0, lum)
        r = clamp(r + t * 0.02)
        g = clamp(g + t * 0.01)

    return clamp(r), clamp(g), clamp(b)


def cinestill_800t(r, g, b):
    """CineStill 800T: Tungsten-balanced, teal shadows, warm highlights, cinematic."""
    # Tungsten balance: strong blue/teal in shadows, warm in highlights
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # Shadow: push towards teal/cyan
    shadow_amount = smoothstep(0.4, 0.0, lum)
    r = clamp(r - shadow_amount * 0.08)
    g = clamp(g + shadow_amount * 0.02)
    b = clamp(b + shadow_amount * 0.10)

    # Highlights: push warm/amber
    highlight_amount = smoothstep(0.6, 1.0, lum)
    r = clamp(r + highlight_amount * 0.06)
    g = clamp(g + highlight_amount * 0.02)
    b = clamp(b - highlight_amount * 0.05)

    # Lift/gamma/gain - cinematic contrast
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.01, 0.02, 0.05),
        gamma=(0.92, 0.95, 1.0),
        gain=(1.08, 0.98, 0.95))

    # Higher contrast
    r = clamp(0.5 + (r - 0.5) * 1.2)
    g = clamp(0.5 + (g - 0.5) * 1.15)
    b = clamp(0.5 + (b - 0.5) * 1.1)

    # Slightly desaturated but with color character
    r, g, b = adjust_saturation(r, g, b, 0.9)

    # Faded blacks
    r = clamp(r * 0.93 + 0.04)
    g = clamp(g * 0.93 + 0.04)
    b = clamp(b * 0.92 + 0.05)

    return clamp(r), clamp(g), clamp(b)


def kodak_gold_200(r, g, b):
    """Kodak Gold 200: Warm golden tone, saturated, iconic warm film."""
    # Moderate warm shift (reduced from 0.9)
    r, g, b = adjust_temperature(r, g, b, 0.35)

    # Golden color grading - less extreme blue reduction
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.025, 0.015, -0.01),
        gamma=(0.94, 0.96, 1.04),
        gain=(1.05, 1.01, 0.94))

    # Subtle yellow/gold into midtones
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    mid_amount = 1.0 - abs(lum - 0.5) * 2
    mid_amount = max(0, mid_amount)
    r = clamp(r + mid_amount * 0.025)
    g = clamp(g + mid_amount * 0.01)
    b = clamp(b - mid_amount * 0.015)

    # Moderate contrast
    r = clamp(0.5 + (r - 0.5) * 1.12)
    g = clamp(0.5 + (g - 0.5) * 1.08)
    b = clamp(0.5 + (b - 0.5) * 1.02)

    # Good saturation
    r, g, b = adjust_saturation(r, g, b, 1.12)

    # Slightly lifted blacks with warmth
    r = clamp(r * 0.95 + 0.035)
    g = clamp(g * 0.96 + 0.025)
    b = clamp(b * 0.96 + 0.02)

    return clamp(r), clamp(g), clamp(b)


def cinestill_50d(r, g, b):
    """CineStill 50D: Daylight, clean, slight cyan shadows, natural cinematic."""
    # Slight cool shift (daylight balanced)
    r, g, b = adjust_temperature(r, g, b, -0.2)

    # Clean color grading - subtle
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.0, 0.01, 0.02),
        gamma=(0.98, 1.0, 1.02),
        gain=(1.02, 1.0, 0.98))

    # Cyan-ish shadows
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    shadow_amount = smoothstep(0.35, 0.0, lum)
    r = clamp(r - shadow_amount * 0.03)
    g = clamp(g + shadow_amount * 0.01)
    b = clamp(b + shadow_amount * 0.04)

    # Gentle contrast
    r = clamp(0.5 + (r - 0.5) * 1.1)
    g = clamp(0.5 + (g - 0.5) * 1.08)
    b = clamp(0.5 + (b - 0.5) * 1.06)

    # Good saturation, natural
    r, g, b = adjust_saturation(r, g, b, 1.08)

    # Very slightly faded
    r = clamp(r * 0.97 + 0.02)
    g = clamp(g * 0.97 + 0.02)
    b = clamp(b * 0.96 + 0.025)

    # Warm highlight tint
    highlight_amount = smoothstep(0.7, 1.0, lum)
    r = clamp(r + highlight_amount * 0.02)
    g = clamp(g + highlight_amount * 0.01)

    return clamp(r), clamp(g), clamp(b)


def fuji_c200(r, g, b):
    """Fuji C200: Cool, slight green cast, muted warm tones, good blues."""
    # Cool temperature
    r, g, b = adjust_temperature(r, g, b, -0.4)

    # Fuji green cast
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(-0.01, 0.02, 0.01),
        gamma=(1.02, 0.96, 1.0),
        gain=(0.96, 1.03, 1.02))

    # Green-ish midtones (Fuji signature)
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    mid_amount = 1.0 - abs(lum - 0.45) * 2.5
    mid_amount = max(0, mid_amount)
    g = clamp(g + mid_amount * 0.025)
    r = clamp(r - mid_amount * 0.01)

    # Moderate contrast
    r = clamp(0.5 + (r - 0.5) * 1.08)
    g = clamp(0.5 + (g - 0.5) * 1.1)
    b = clamp(0.5 + (b - 0.5) * 1.06)

    # Slightly muted saturation
    r, g, b = adjust_saturation(r, g, b, 0.95)

    # Lifted blacks
    r = clamp(r * 0.95 + 0.03)
    g = clamp(g * 0.95 + 0.035)
    b = clamp(b * 0.95 + 0.03)

    return clamp(r), clamp(g), clamp(b)


def fuji_xtra_400(r, g, b):
    """Fuji Superia X-TRA 400: Punchy, vibrant greens/blues, slightly cool."""
    # Slightly cool
    r, g, b = adjust_temperature(r, g, b, -0.25)

    # Punchy color grading
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.0, 0.015, 0.02),
        gamma=(1.0, 0.94, 0.98),
        gain=(1.0, 1.04, 1.02))

    # Boost greens and blues selectively
    h, s, l = rgb_to_hsl(r, g, b)
    # Green range (0.2-0.45)
    if 0.15 < h < 0.5:
        green_boost = smoothstep(0.15, 0.25, h) * smoothstep(0.5, 0.4, h)
        s = clamp(s + green_boost * 0.15, 0, 1)
    # Blue range (0.5-0.72)
    if 0.45 < h < 0.75:
        blue_boost = smoothstep(0.45, 0.55, h) * smoothstep(0.75, 0.65, h)
        s = clamp(s + blue_boost * 0.1, 0, 1)
    r, g, b = hsl_to_rgb(h, s, l)

    # Higher contrast - punchy
    r = clamp(0.5 + (r - 0.5) * 1.15)
    g = clamp(0.5 + (g - 0.5) * 1.15)
    b = clamp(0.5 + (b - 0.5) * 1.1)

    # Good saturation
    r, g, b = adjust_saturation(r, g, b, 1.12)

    # Slightly faded blacks
    r = clamp(r * 0.96 + 0.025)
    g = clamp(g * 0.96 + 0.03)
    b = clamp(b * 0.96 + 0.03)

    return clamp(r), clamp(g), clamp(b)


def warm_promist(r, g, b):
    """Warm Black Pro-Mist: Iwai Shunji style (April Story, Love Letter).
    Dreamy, soft, milky highlights, warm pastel tones, lifted blacks,
    low contrast, gentle halation feel through color alone."""
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # 1. Warm base temperature
    r, g, b = adjust_temperature(r, g, b, 0.5)

    # 2. Lift/gamma/gain - soft, low contrast, warm
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.05, 0.04, 0.03),
        gamma=(0.88, 0.90, 0.95),
        gain=(1.02, 0.98, 0.93))

    # 3. Heavily lifted, milky blacks (Pro-Mist signature)
    r = clamp(r * 0.82 + 0.12)
    g = clamp(g * 0.83 + 0.11)
    b = clamp(b * 0.84 + 0.09)

    # 4. Very low contrast - dreamy, flat
    r = clamp(0.5 + (r - 0.5) * 0.85)
    g = clamp(0.5 + (g - 0.5) * 0.83)
    b = clamp(0.5 + (b - 0.5) * 0.80)

    # 5. Highlight bloom simulation - push highlights towards warm white
    highlight_amount = smoothstep(0.55, 0.9, lum)
    r = clamp(r + highlight_amount * 0.08)
    g = clamp(g + highlight_amount * 0.06)
    b = clamp(b + highlight_amount * 0.03)

    # 6. Midtone warmth - peach/cream tint
    mid_amount = 1.0 - abs(lum - 0.45) * 2.5
    mid_amount = max(0, mid_amount)
    r = clamp(r + mid_amount * 0.03)
    g = clamp(g + mid_amount * 0.01)
    b = clamp(b - mid_amount * 0.02)

    # 7. Desaturated, pastel feel
    r, g, b = adjust_saturation(r, g, b, 0.75)

    # 8. Shadow warmth (not cold)
    shadow_amount = smoothstep(0.3, 0.0, lum)
    r = clamp(r + shadow_amount * 0.03)
    g = clamp(g + shadow_amount * 0.015)

    return clamp(r), clamp(g), clamp(b)


def warm_promist_strong(r, g, b):
    """Warm Black Pro-Mist (Strong): More intense dreamy/hazy version.
    Even softer, more milky, stronger bloom feel."""
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # Warm base
    r, g, b = adjust_temperature(r, g, b, 0.6)

    # Lift/gamma/gain
    r, g, b = lift_gamma_gain(r, g, b,
        lift=(0.07, 0.06, 0.04),
        gamma=(0.85, 0.87, 0.93),
        gain=(1.0, 0.96, 0.90))

    # Very milky blacks
    r = clamp(r * 0.75 + 0.17)
    g = clamp(g * 0.76 + 0.15)
    b = clamp(b * 0.78 + 0.12)

    # Very low contrast
    r = clamp(0.5 + (r - 0.5) * 0.75)
    g = clamp(0.5 + (g - 0.5) * 0.73)
    b = clamp(0.5 + (b - 0.5) * 0.70)

    # Strong highlight bloom
    highlight_amount = smoothstep(0.45, 0.85, lum)
    r = clamp(r + highlight_amount * 0.12)
    g = clamp(g + highlight_amount * 0.09)
    b = clamp(b + highlight_amount * 0.05)

    # Cream midtone tint
    mid_amount = 1.0 - abs(lum - 0.45) * 2.5
    mid_amount = max(0, mid_amount)
    r = clamp(r + mid_amount * 0.04)
    g = clamp(g + mid_amount * 0.015)
    b = clamp(b - mid_amount * 0.025)

    # Very desaturated, ethereal
    r, g, b = adjust_saturation(r, g, b, 0.65)

    # Warm shadows
    shadow_amount = smoothstep(0.3, 0.0, lum)
    r = clamp(r + shadow_amount * 0.04)
    g = clamp(g + shadow_amount * 0.02)

    return clamp(r), clamp(g), clamp(b)


# ─── LUT Generation ───

FILM_STOCKS = [
    ("kodak_cp200", "Kodak CP200", kodak_colorplus_200, "film"),
    ("cinestill_800t", "CineStill 800T", cinestill_800t, "film"),
    ("kodak_gold200", "Kodak Gold200", kodak_gold_200, "film"),
    ("cinestill_50d", "CineStill 50D", cinestill_50d, "film"),
    ("fuji_c200", "Fuji C200", fuji_c200, "film"),
    ("fuji_xtra400", "Fuji X-TRA400", fuji_xtra_400, "film"),
    ("warm_promist", "Warm ProMist", warm_promist, "film"),
    ("warm_promist_s", "ProMist Strong", warm_promist_strong, "film"),
]


def generate_cube(film_id, display_name, transform_fn, output_dir):
    """Generate a .cube LUT file for a film stock simulation."""
    cube_path = os.path.join(output_dir, f"{film_id}_filter.cube")

    print(f"  Generating {display_name}...")
    with open(cube_path, 'w') as f:
        f.write(f'# Film simulation: {display_name}\n')
        f.write(f'TITLE "{display_name}"\n')
        f.write(f'LUT_3D_SIZE {LUT_SIZE}\n')
        f.write('DOMAIN_MIN 0.0 0.0 0.0\n')
        f.write('DOMAIN_MAX 1.0 1.0 1.0\n\n')

        count = 0
        for b_idx in range(LUT_SIZE):
            b = b_idx / (LUT_SIZE - 1)
            for g_idx in range(LUT_SIZE):
                g = g_idx / (LUT_SIZE - 1)
                for r_idx in range(LUT_SIZE):
                    r = r_idx / (LUT_SIZE - 1)
                    ro, go, bo = transform_fn(r, g, b)
                    f.write(f'{ro:.6f} {go:.6f} {bo:.6f}\n')
                    count += 1

    size_kb = os.path.getsize(cube_path) / 1024
    print(f"  ✅ {cube_path} ({size_kb:.1f} KB) - {count} entries")
    return cube_path


def main():
    output_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'luts')
    os.makedirs(output_dir, exist_ok=True)

    print("🎬 Film Stock LUT Generator")
    print("━━━━━━━━━━━━━━━━━━━━━━━━━━━")
    print(f"Output: {output_dir}\n")

    for film_id, display_name, transform_fn, category in FILM_STOCKS:
        generate_cube(film_id, display_name, transform_fn, output_dir)

    print(f"\n✅ Generated {len(FILM_STOCKS)} film stock LUTs!")
    print("\nNext: run convert_cube_to_png.dart for each .cube file")


if __name__ == '__main__':
    main()
