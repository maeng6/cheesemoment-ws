#!/usr/bin/env python3
"""Generate a pastel dreamy cherry blossom LUT.

Reproduces a specific look:
- Strong pink/lavender cast throughout
- Significantly lifted shadows (faded film)
- Reduced contrast and saturation (pastel)
- Dreamy, soft, high-key feel
- Greens heavily muted, blues shifted to pastel
"""

import math
import os
import shutil


def clamp(v, lo=0.0, hi=1.0):
    return max(lo, min(hi, v))


def luminance(r, g, b):
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def mix(a, b, t):
    return a + (b - a) * t


def smoothstep(edge0, edge1, x):
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def apply_tone_curve(v):
    """Lift shadows, compress highlights, reduce contrast."""
    # Lift deep blacks to ~11%
    shadow_lift = 0.11
    # Slightly compress highlights
    highlight_compress = 0.96

    out = v * (highlight_compress - shadow_lift) + shadow_lift

    # Reduce contrast (flatten the curve)
    mid = 0.5
    contrast = 0.82
    out = (out - mid) * contrast + mid

    return clamp(out)


def transform_pixel(r, g, b):
    """Transform a single RGB pixel (0-1 range) to pastel blossom look."""

    orig_lum = luminance(r, g, b)

    # === 1. Exposure boost (+0.35 stops) ===
    exp_mult = pow(2.0, 0.35)
    r *= exp_mult
    g *= exp_mult
    b *= exp_mult

    # === 2. Tone curve (lift shadows, reduce contrast) ===
    r = apply_tone_curve(r)
    g = apply_tone_curve(g)
    b = apply_tone_curve(b)

    # === 3. Selective desaturation ===
    lum = luminance(r, g, b)

    # Base desaturation: ~50%
    base_sat = 0.52

    # Extra desaturation for greens (mute vegetation)
    # Detect green-ish pixels: G > R and G > B
    green_dominance = clamp((g - max(r, b)) * 4.0)
    sat_factor = mix(base_sat, 0.35, green_dominance)

    r = mix(lum, r, sat_factor)
    g = mix(lum, g, sat_factor)
    b = mix(lum, b, sat_factor)

    # === 4. Pink/lavender color cast ===
    lum2 = luminance(r, g, b)

    # Shadow zone: warm pink tint
    shadow_w = pow(1.0 - smoothstep(0.0, 0.65, lum2), 1.3)
    r += 0.065 * shadow_w
    g -= 0.015 * shadow_w
    b += 0.045 * shadow_w

    # Midtone zone: soft pink/lavender
    midtone_w = 4.0 * lum2 * (1.0 - lum2)
    r += 0.045 * midtone_w
    g -= 0.010 * midtone_w
    b += 0.035 * midtone_w

    # Highlight zone: very subtle warm pink
    highlight_w = smoothstep(0.55, 1.0, lum2)
    r += 0.025 * highlight_w
    g += 0.005 * highlight_w
    b += 0.020 * highlight_w

    # === 5. Floor lift (ensure no deep blacks, pink-tinted) ===
    r = max(r, 0.105)
    g = max(g, 0.085)
    b = max(b, 0.095)

    # === 6. Subtle warmth in midtones ===
    mid_w = smoothstep(0.2, 0.5, lum2) * smoothstep(0.8, 0.5, lum2)
    r += 0.012 * mid_w
    g += 0.003 * mid_w

    return (clamp(r), clamp(g), clamp(b))


def main():
    size = 64
    title = "Pastel Blossom"
    category = "warm"
    grain = "15 20 45"

    # Build .cube content
    lines = []
    lines.append(f'TITLE "{title}"')
    lines.append(f"# CATEGORY {category}")
    lines.append(f"# GRAIN {grain}")
    lines.append(f"LUT_3D_SIZE {size}")
    lines.append("")

    total = size * size * size
    count = 0

    for b_idx in range(size):
        for g_idx in range(size):
            for r_idx in range(size):
                ri = r_idx / (size - 1)
                gi = g_idx / (size - 1)
                bi = b_idx / (size - 1)

                ro, go, bo = transform_pixel(ri, gi, bi)

                lines.append(f"{ro:.6f} {go:.6f} {bo:.6f}")

                count += 1
                if count % 50000 == 0:
                    pct = count / total * 100
                    print(f"  {pct:.0f}%...")

    content = "\n".join(lines) + "\n"

    # Save to assets/luts/ (for next build)
    asset_path = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        "assets",
        "luts",
        "Pastel_Blossom.cube",
    )
    with open(asset_path, "w") as f:
        f.write(content)
    print(f"Saved: {asset_path}")

    # Also save to ~/Documents/ (for immediate runtime access)
    doc_path = os.path.expanduser("~/Documents/Pastel_Blossom.cube")
    shutil.copy2(asset_path, doc_path)
    print(f"Copied: {doc_path}")

    print("Done!")


if __name__ == "__main__":
    main()
