#!/usr/bin/env python3
"""
Analyze film grain by comparing grain vs no-grain image versions.

Extracts grain characteristics:
- Amount (intensity/strength of the grain)
- Size (spatial frequency / granularity)
- Luminance dependency (grain in shadows vs highlights)

Usage:
    python3 tool/analyze_grain.py <grain_image> <nograin_image>
"""

import subprocess
import sys
import os
import tempfile
import math
import struct


def decode_image_to_rgba(path):
    """Decode an image to raw RGBA bytes using sips + ImageMagick."""
    result = subprocess.run(
        ['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', path],
        capture_output=True, text=True
    )
    width = height = 0
    for line in result.stdout.splitlines():
        if 'pixelWidth' in line:
            width = int(line.split(':')[1].strip())
        if 'pixelHeight' in line:
            height = int(line.split(':')[1].strip())

    if width == 0 or height == 0:
        raise ValueError(f"Could not get dimensions for {path}")

    with tempfile.NamedTemporaryFile(suffix='.png', delete=False) as tmp:
        tmp_path = tmp.name

    try:
        subprocess.run(
            ['sips', '-s', 'format', 'png', path, '--out', tmp_path],
            capture_output=True, check=True
        )
        with tempfile.NamedTemporaryFile(suffix='.rgba', delete=False) as tmp2:
            tmp2_path = tmp2.name

        subprocess.run(
            ['convert', tmp_path, '-depth', '8', f'rgba:{tmp2_path}'],
            capture_output=True, check=True
        )

        with open(tmp2_path, 'rb') as f:
            raw_data = f.read()

        os.unlink(tmp2_path)
    finally:
        os.unlink(tmp_path)

    return raw_data, width, height


def analyze_grain(grain_data, nograin_data, width, height):
    """Compare grain vs no-grain to extract grain characteristics."""

    # Compute per-pixel luminance difference
    diffs = []  # (luminance_of_nograin, diff_r, diff_g, diff_b)

    sample_step = 2  # Sample every 2nd pixel for speed

    for y in range(0, height, sample_step):
        for x in range(0, width, sample_step):
            offset = (y * width + x) * 4
            if offset + 4 > len(grain_data) or offset + 4 > len(nograin_data):
                continue

            gr = grain_data[offset] / 255.0
            gg = grain_data[offset + 1] / 255.0
            gb = grain_data[offset + 2] / 255.0

            nr = nograin_data[offset] / 255.0
            ng = nograin_data[offset + 1] / 255.0
            nb = nograin_data[offset + 2] / 255.0

            # Luminance of the clean (no-grain) pixel
            lum = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb

            # Grain = difference
            dr = gr - nr
            dg = gg - ng
            db = gb - nb

            diffs.append((lum, dr, dg, db))

    total = len(diffs)
    print(f"\n=== Grain Analysis ({total:,} samples) ===\n")

    # Overall grain statistics
    all_dr = [d[1] for d in diffs]
    all_dg = [d[2] for d in diffs]
    all_db = [d[3] for d in diffs]
    all_lum_diff = [0.2126 * d[1] + 0.7152 * d[2] + 0.0722 * d[3] for d in diffs]

    def std(vals):
        m = sum(vals) / len(vals)
        return math.sqrt(sum((v - m) ** 2 for v in vals) / len(vals))

    def mean(vals):
        return sum(vals) / len(vals)

    std_r = std(all_dr)
    std_g = std(all_dg)
    std_b = std(all_db)
    std_lum = std(all_lum_diff)

    mean_r = mean(all_dr)
    mean_g = mean(all_dg)
    mean_b = mean(all_db)

    print(f"  Mean difference  R={mean_r:+.6f}  G={mean_g:+.6f}  B={mean_b:+.6f}")
    print(f"  StdDev           R={std_r:.6f}   G={std_g:.6f}   B={std_b:.6f}")
    print(f"  StdDev luminance: {std_lum:.6f}")
    print(f"  StdDev in 8-bit:  R={std_r*255:.2f}   G={std_g*255:.2f}   B={std_b*255:.2f}")
    print(f"  StdDev lum 8-bit: {std_lum*255:.2f}")

    # Per-channel max absolute difference
    max_dr = max(abs(d[1]) for d in diffs)
    max_dg = max(abs(d[2]) for d in diffs)
    max_db = max(abs(d[3]) for d in diffs)
    print(f"  Max abs diff     R={max_dr:.6f}   G={max_dg:.6f}   B={max_db:.6f}")
    print(f"  Max abs 8-bit    R={max_dr*255:.1f}      G={max_dg*255:.1f}      B={max_db*255:.1f}")

    # Luminance-dependent grain analysis (shadows / midtones / highlights)
    shadows = [d for d in diffs if d[0] < 0.25]
    midtones = [d for d in diffs if 0.25 <= d[0] < 0.75]
    highlights = [d for d in diffs if d[0] >= 0.75]

    print(f"\n  === Luminance Dependency ===")
    for zone_name, zone_data in [("Shadows (<0.25)", shadows),
                                   ("Midtones (0.25-0.75)", midtones),
                                   ("Highlights (>0.75)", highlights)]:
        if len(zone_data) == 0:
            print(f"  {zone_name}: no samples")
            continue
        zone_lum_diff = [0.2126 * d[1] + 0.7152 * d[2] + 0.0722 * d[3] for d in zone_data]
        zone_std = std(zone_lum_diff)
        zone_std_r = std([d[1] for d in zone_data])
        zone_std_g = std([d[2] for d in zone_data])
        zone_std_b = std([d[3] for d in zone_data])
        print(f"  {zone_name}: count={len(zone_data):,}")
        print(f"    StdDev   R={zone_std_r:.6f}  G={zone_std_g:.6f}  B={zone_std_b:.6f}  Lum={zone_std:.6f}")
        print(f"    8-bit    R={zone_std_r*255:.2f}     G={zone_std_g*255:.2f}     B={zone_std_b*255:.2f}     Lum={zone_std*255:.2f}")

    # Spatial frequency analysis - compute autocorrelation at different lags
    print(f"\n  === Spatial Frequency (Grain Size) ===")

    # Sample a horizontal strip for autocorrelation
    mid_y = height // 2
    strip_len = min(width, 1000)
    strip = []
    for x in range(strip_len):
        offset = (mid_y * width + x) * 4
        if offset + 4 > len(grain_data) and offset + 4 > len(nograin_data):
            break
        gr = grain_data[offset] / 255.0
        nr = nograin_data[offset] / 255.0
        strip.append(gr - nr)

    if len(strip) > 100:
        strip_mean = mean(strip)
        strip_var = sum((s - strip_mean) ** 2 for s in strip) / len(strip)

        if strip_var > 0:
            print(f"  Horizontal strip autocorrelation (lag → correlation):")
            for lag in [1, 2, 3, 4, 5, 8, 12, 16, 24, 32]:
                if lag >= len(strip):
                    break
                cov = sum((strip[i] - strip_mean) * (strip[i + lag] - strip_mean)
                         for i in range(len(strip) - lag)) / (len(strip) - lag)
                corr = cov / strip_var
                bar = '#' * int(max(0, corr) * 40)
                print(f"    lag {lag:2d}: {corr:+.4f}  {bar}")

    # Color correlation (is grain monochromatic or colored?)
    print(f"\n  === Color Correlation ===")

    rg_corr_num = sum((d[1] - mean_r) * (d[2] - mean_g) for d in diffs[:100000])
    rg_corr_den = math.sqrt(sum((d[1] - mean_r)**2 for d in diffs[:100000]) *
                             sum((d[2] - mean_g)**2 for d in diffs[:100000]))
    rg_corr = rg_corr_num / rg_corr_den if rg_corr_den > 0 else 0

    rb_corr_num = sum((d[1] - mean_r) * (d[3] - mean_b) for d in diffs[:100000])
    rb_corr_den = math.sqrt(sum((d[1] - mean_r)**2 for d in diffs[:100000]) *
                             sum((d[3] - mean_b)**2 for d in diffs[:100000]))
    rb_corr = rb_corr_num / rb_corr_den if rb_corr_den > 0 else 0

    print(f"  R-G correlation: {rg_corr:.4f}")
    print(f"  R-B correlation: {rb_corr:.4f}")
    if rg_corr > 0.8 and rb_corr > 0.8:
        print(f"  → Grain is MONOCHROMATIC (luminance-only)")
    elif rg_corr > 0.5 and rb_corr > 0.5:
        print(f"  → Grain is mostly monochromatic with slight color variation")
    else:
        print(f"  → Grain has CHROMATIC component (per-channel noise)")

    # Suggest parameters
    print(f"\n  === Suggested Parameters ===")

    # Amount: Based on std deviation of luminance noise
    # Our shader uses grainAmount as 0-100 scale
    # The noise amplitude in the shader is: grainAmount/100 * 0.12 * hash_result
    # hash_result is roughly -1 to 1, so effective range is ±0.12 * amount/100
    # std of uniform[-1,1] = 1/sqrt(3) ≈ 0.577
    # For 3-octave: combined std ≈ 0.12 * (0.5 + 0.3 + 0.2) = 0.12
    # So: std_lum ≈ 0.12 * (amount/100) * 0.577
    # Solve for amount: amount = std_lum / (0.12 * 0.577) * 100

    estimated_amount = std_lum / (0.12 * 0.577) * 100

    # Size: Based on autocorrelation falloff (higher correlation at lag=2 → bigger grain)
    # Rough mapping from correlation at lag 2
    if len(strip) > 100 and strip_var > 0:
        cov2 = sum((strip[i] - strip_mean) * (strip[i + 2] - strip_mean)
                    for i in range(len(strip) - 2)) / (len(strip) - 2)
        corr2 = cov2 / strip_var
        # corr2 near 0 → tiny grain (size ~10), corr2 near 0.5 → medium (size ~50), corr2 near 0.8 → large (size ~80)
        estimated_size = max(5, min(95, corr2 * 100))
    else:
        estimated_size = 25

    # Frequency: Based on the density/coverage of visible grain
    # Higher frequency means more variation per pixel
    estimated_freq = max(10, min(90, estimated_amount * 0.8))

    print(f"  grainAmount:    {estimated_amount:.1f}")
    print(f"  grainSize:      {estimated_size:.1f}")
    print(f"  grainFrequency: {estimated_freq:.1f}")

    return estimated_amount, estimated_size, estimated_freq


def main():
    if len(sys.argv) < 3:
        print("Usage: python3 tool/analyze_grain.py <grain_image> <nograin_image>")
        sys.exit(1)

    grain_path = sys.argv[1]
    nograin_path = sys.argv[2]

    print(f"Grain image:    {grain_path}")
    print(f"No-grain image: {nograin_path}")

    print("\nDecoding grain image...")
    grain_data, gw, gh = decode_image_to_rgba(grain_path)
    print(f"  {gw}x{gh}")

    print("Decoding no-grain image...")
    nograin_data, nw, nh = decode_image_to_rgba(nograin_path)
    print(f"  {nw}x{nh}")

    if gw != nw or gh != nh:
        print(f"WARNING: Dimensions don't match! {gw}x{gh} vs {nw}x{nh}")

    amount, size, freq = analyze_grain(grain_data, nograin_data, gw, gh)

    print(f"\n# For .cube file:")
    print(f"# GRAIN {amount:.0f} {size:.0f} {freq:.0f}")


if __name__ == '__main__':
    main()
