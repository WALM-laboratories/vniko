#!/usr/bin/env python3
"""Fit the supplied art into the PSP's static XMB image slots."""

import sys

from PIL import Image, ImageOps


def main(source, destination, slot):
    with Image.open(source) as image:
        image = ImageOps.exif_transpose(image)
        if slot == "icon":
            logo = ImageOps.contain(image.convert("RGBA"), (136, 72), Image.Resampling.LANCZOS)
            output = Image.new("RGBA", (144, 80))
            output.paste(logo, ((output.width - logo.width) // 2, (output.height - logo.height) // 2))
        else:
            output = ImageOps.fit(image.convert("RGB"), (480, 272), Image.Resampling.LANCZOS)
        output.save(destination, optimize=True)


if __name__ == "__main__":
    if len(sys.argv) != 4 or sys.argv[3] not in ("icon", "background"):
        raise SystemExit("usage: prepare_xmb_image.py SOURCE DESTINATION {icon,background}")
    main(*sys.argv[1:])
