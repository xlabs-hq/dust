import React from "react";

// The Dust wordmark as data — the same cell grid as priv/static/images/logo.svg,
// laid out horizontally. 1 = lit cell, 0 = ghost cell.
const GLYPHS: number[][][] = [
  // d
  [
    [0, 0, 1],
    [1, 1, 1],
    [1, 0, 1],
    [1, 1, 1],
  ],
  // u
  [
    [0, 0, 0],
    [1, 0, 1],
    [1, 0, 1],
    [1, 1, 0],
  ],
  // s
  [
    [0, 1, 1],
    [1, 0, 0],
    [0, 0, 1],
    [1, 1, 0],
  ],
  // t
  [
    [1, 0, 0],
    [1, 1, 0],
    [1, 0, 0],
    [1, 1, 1],
  ],
];

const ROWS = 4;
const COLS = 3;
const GLYPH_GAP = 1; // in cells

/**
 * The Dust logo, drawn live so it inherits `currentColor`.
 * Lit cells render at full color, unlit cells as faint ghosts —
 * the letters look assembled from settled dust.
 */
export function PixelMark({
  cell = 4,
  gap = 1,
  className,
}: {
  cell?: number;
  gap?: number;
  className?: string;
}) {
  const pitch = cell + gap;
  const glyphWidth = COLS * pitch - gap;
  const width =
    GLYPHS.length * glyphWidth + (GLYPHS.length - 1) * GLYPH_GAP * pitch;
  const height = ROWS * pitch - gap;

  return (
    <svg
      width={width}
      height={height}
      viewBox={`0 0 ${width} ${height}`}
      role="img"
      aria-label="Dust"
      className={className}
    >
      {GLYPHS.map((glyph, g) => {
        const offsetX = g * (glyphWidth + GLYPH_GAP * pitch);
        return glyph.map((row, y) =>
          row.map((lit, x) => (
            <rect
              key={`${g}-${y}-${x}`}
              x={offsetX + x * pitch}
              y={y * pitch}
              width={cell}
              height={cell}
              fill="currentColor"
              opacity={lit ? 1 : 0.14}
            />
          )),
        );
      })}
    </svg>
  );
}
