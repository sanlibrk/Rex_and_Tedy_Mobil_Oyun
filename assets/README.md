# Rex and Teddy artwork

Original 2D production-source illustrations. The character shapes refer to the
private toy photographs; the photographs, packaging and commercial marks are not
included in this repository.

- `branding/app-icon.svg`: editable full-bleed artwork with both characters.
  `branding/app-icon.png` is a 1024 × 1024 opaque RGB export. The platform applies
  its own corner mask.
- `characters/`: Rex and Teddy in idle, run A, run B, and jump poses.
  All PNG exports are transparent 256 × 256 frames with matching SVG sources.
  Pose variants use a common 256 × 256 viewbox. Mirror on the X axis for left.
  For the two-frame run loop, start at about 8 frames per second and tune in game.
- Krita, Illustrator, Inkscape and other SVG-capable editors can open the vector sources.
  Re-export at 256 px for sprites and 1024 px for the icon; use opaque RGB for the icon.
