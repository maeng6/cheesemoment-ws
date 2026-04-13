#!/usr/bin/env python3
"""
Create a .cube 3D LUT from a before/after image pair.

Samples corresponding pixels from the original (before) and edited (after)
images, then builds a 64^3 LUT that maps the original colors to the edited
colors using nearest-neighbor averaging in 3D color space.

Usage:
    python3 tool/create_lut_from_pair.py <before_image> <after_image> [--title NAME] [--output PATH] [--size SIZE]

Example:
    python3 tool/create_lut_from_pair.py original.png edited.jpg --title "Warm Vintage" --output assets/luts/warm_vintage.cube
"""

import subprocess
import struct
import sys
import os
import tempfile
import argparse
from collections import defaultdict


def decode_image_to_rgba(path):
    """Decode an image to raw RGBA bytes using sips + raw conversion."""
    # First get dimensions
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

    # Convert to PNG first (handles HEIC, JPG, etc.)
    with tempfile.NamedTemporaryFile(suffix='.png', delete=False) as tmp:
        tmp_path = tmp.name

    try:
        subprocess.run(
            ['sips', '-s', 'format', 'png', path, '--out', tmp_path],
            capture_output=True, check=True
        )
        # Now convert PNG to raw RGBA using sips
        with tempfile.NamedTemporaryFile(suffix='.tiff', delete=False) as tmp2:
            tmp2_path = tmp2.name

        subprocess.run(
            ['sips', '-s', 'format', 'tiff', tmp_path, '--out', tmp2_path],
            capture_output=True, check=True
        )

        # Use convert (ImageMagick) to get raw RGBA
        with tempfile.NamedTemporaryFile(suffix='.rgba', delete=False) as tmp3:
            tmp3_path = tmp3.name

        subprocess.run(
            ['convert', tmp_path, '-depth', '8', f'rgba:{tmp3_path}'],
            capture_output=True, check=True
        )

        with open(tmp3_path, 'rb') as f:
            raw_data = f.read()

        os.unlink(tmp2_path)
        os.unlink(tmp3_path)
    finally:
        os.unlink(tmp_path)

    return raw_data, width, height


def get_pixel(data, width, x, y):
    """Get RGBA pixel at (x, y) from raw RGBA data."""
    offset = (y * width + x) * 4
    if offset + 4 > len(data):
        return None
    r = data[offset]
    g = data[offset + 1]
    b = data[offset + 2]
    return (r, g, b)


def build_lut(before_data, after_data, before_w, before_h, after_w, after_h, lut_size=64):
    """Build a 3D LUT from before/after pixel samples."""
    # We need to map from before-image coordinates to after-image coordinates
    # Images might have different dimensions, so we use relative coordinates

    # Accumulate color mappings in LUT cells
    # Each cell stores sum of (output_r, output_g, output_b) and count
    lut_sum = {}  # key: (ri, gi, bi) -> [sum_r, sum_g, sum_b, count]

    # Initialize
    for bi in range(lut_size):
        for gi in range(lut_size):
            for ri in range(lut_size):
                lut_sum[(ri, gi, bi)] = [0.0, 0.0, 0.0, 0]

    # Sample pixels from the images
    # Use a grid of sample points
    sample_step = 1  # Sample every pixel for maximum accuracy
    total_samples = 0

    for sy in range(0, before_h, sample_step):
        for sx in range(0, before_w, sample_step):
            # Get corresponding position in after image
            ax = int(sx * after_w / before_w)
            ay = int(sy * after_h / before_h)

            if ax >= after_w:
                ax = after_w - 1
            if ay >= after_h:
                ay = after_h - 1

            before_pixel = get_pixel(before_data, before_w, sx, sy)
            after_pixel = get_pixel(after_data, after_w, ax, ay)

            if before_pixel is None or after_pixel is None:
                continue

            # Map before pixel to LUT cell
            ri = int(before_pixel[0] / 255.0 * (lut_size - 1) + 0.5)
            gi = int(before_pixel[1] / 255.0 * (lut_size - 1) + 0.5)
            bi = int(before_pixel[2] / 255.0 * (lut_size - 1) + 0.5)

            ri = min(ri, lut_size - 1)
            gi = min(gi, lut_size - 1)
            bi = min(bi, lut_size - 1)

            key = (ri, gi, bi)
            lut_sum[key][0] += after_pixel[0] / 255.0
            lut_sum[key][1] += after_pixel[1] / 255.0
            lut_sum[key][2] += after_pixel[2] / 255.0
            lut_sum[key][3] += 1
            total_samples += 1

    print(f"  Sampled {total_samples:,} pixel pairs")

    # Build the LUT array
    lut = {}
    filled = 0
    for key, val in lut_sum.items():
        if val[3] > 0:
            lut[key] = (val[0] / val[3], val[1] / val[3], val[2] / val[3])
            filled += 1
        else:
            # No samples for this cell — use identity (input = output)
            ri, gi, bi = key
            lut[key] = (ri / (lut_size - 1), gi / (lut_size - 1), bi / (lut_size - 1))

    print(f"  LUT cells filled: {filled}/{lut_size**3} ({filled*100/lut_size**3:.1f}%)")

    # Interpolate empty cells from nearest filled cells
    # Use many passes; each pass uses previously interpolated cells too
    filled_set = set(k for k, v in lut_sum.items() if v[3] > 0)  # original data
    interp_set = set()  # interpolated cells

    max_passes = 64  # enough to cover the entire cube
    for pass_num in range(max_passes):
        changed = 0
        new_interp = []
        for bi in range(lut_size):
            for gi in range(lut_size):
                for ri in range(lut_size):
                    key = (ri, gi, bi)
                    if key in filled_set or key in interp_set:
                        continue  # Already has data

                    # Average from 6-connected neighbors (original + interpolated)
                    neighbors = []
                    weights = []
                    for dr, dg, db in [(-1,0,0),(1,0,0),(0,-1,0),(0,1,0),(0,0,-1),(0,0,1)]:
                        nr, ng, nb = ri+dr, gi+dg, bi+db
                        if 0 <= nr < lut_size and 0 <= ng < lut_size and 0 <= nb < lut_size:
                            nkey = (nr, ng, nb)
                            if nkey in filled_set:
                                neighbors.append(lut[nkey])
                                weights.append(2.0)  # original data weighted more
                            elif nkey in interp_set:
                                neighbors.append(lut[nkey])
                                weights.append(1.0)

                    if neighbors:
                        total_w = sum(weights)
                        avg_r = sum(n[0] * w for n, w in zip(neighbors, weights)) / total_w
                        avg_g = sum(n[1] * w for n, w in zip(neighbors, weights)) / total_w
                        avg_b = sum(n[2] * w for n, w in zip(neighbors, weights)) / total_w
                        lut[key] = (avg_r, avg_g, avg_b)
                        new_interp.append(key)
                        changed += 1

        for k in new_interp:
            interp_set.add(k)

        if changed == 0:
            break
        total_filled = len(filled_set) + len(interp_set)
        print(f"  Interpolation pass {pass_num+1}: +{changed} cells (total {total_filled}/{lut_size**3} = {total_filled*100/lut_size**3:.1f}%)")

    # Final: for any remaining empty cells, blend identity with nearest filled cell
    remaining = 0
    for bi in range(lut_size):
        for gi in range(lut_size):
            for ri in range(lut_size):
                key = (ri, gi, bi)
                if key not in filled_set and key not in interp_set:
                    remaining += 1
    if remaining > 0:
        print(f"  Remaining unfilled cells (identity fallback): {remaining}")

    return lut, lut_size


def write_cube(lut, lut_size, output_path, title="Custom Filter", category="standard"):
    """Write LUT to .cube file."""
    with open(output_path, 'w') as f:
        f.write(f'TITLE "{title}"\n')
        f.write(f'# CATEGORY {category}\n')
        f.write(f'LUT_3D_SIZE {lut_size}\n')
        f.write('\n')

        # .cube order: R fastest, G middle, B slowest
        for bi in range(lut_size):
            for gi in range(lut_size):
                for ri in range(lut_size):
                    r, g, b = lut[(ri, gi, bi)]
                    r = max(0.0, min(1.0, r))
                    g = max(0.0, min(1.0, g))
                    b = max(0.0, min(1.0, b))
                    f.write(f'{r:.6f} {g:.6f} {b:.6f}\n')

    print(f"  Written to {output_path}")


def main():
    parser = argparse.ArgumentParser(description='Create .cube LUT from before/after image pair')
    parser.add_argument('before', help='Path to original (before) image')
    parser.add_argument('after', help='Path to edited (after) image')
    parser.add_argument('--title', default='Custom Filter', help='LUT title')
    parser.add_argument('--category', default='standard', help='Filter category')
    parser.add_argument('--output', default=None, help='Output .cube path')
    parser.add_argument('--size', type=int, default=64, help='LUT size (default 64)')
    args = parser.parse_args()

    if args.output is None:
        safe_title = args.title.lower().replace(' ', '_').replace('-', '_')
        args.output = f'assets/luts/{safe_title}.cube'

    print(f"Creating LUT: {args.title}")
    print(f"  Before: {args.before}")
    print(f"  After:  {args.after}")

    print("\nDecoding before image...")
    before_data, bw, bh = decode_image_to_rgba(args.before)
    print(f"  {bw}x{bh} ({len(before_data):,} bytes)")

    print("Decoding after image...")
    after_data, aw, ah = decode_image_to_rgba(args.after)
    print(f"  {aw}x{ah} ({len(after_data):,} bytes)")

    print(f"\nBuilding {args.size}^3 LUT...")
    lut, lut_size = build_lut(before_data, after_data, bw, bh, aw, ah, args.size)

    print(f"\nWriting .cube file...")
    os.makedirs(os.path.dirname(args.output), exist_ok=True)
    write_cube(lut, lut_size, args.output, args.title, args.category)

    total_entries = lut_size ** 3
    print(f"\nDone! LUT: {lut_size}x{lut_size}x{lut_size} = {total_entries:,} entries")
    print(f"File: {args.output}")


if __name__ == '__main__':
    main()
