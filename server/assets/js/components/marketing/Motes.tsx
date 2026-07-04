import React, { useEffect, useRef } from "react";

type Mote = {
  x: number;
  y: number;
  r: number;
  vx: number;
  vy: number;
  baseAlpha: number;
  phase: number;
  twinkle: number;
  ember: boolean;
};

const FOG = "232, 222, 205";
const EMBER = "255, 199, 115";

/**
 * A field of drifting dust motes on a single canvas.
 * Fills its parent (which must be positioned); fades out toward the bottom.
 * Under prefers-reduced-motion it draws one static frame and stops.
 */
export function Motes({ density = 1 }: { density?: number }) {
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;

    const reducedMotion = window.matchMedia(
      "(prefers-reduced-motion: reduce)",
    ).matches;

    let motes: Mote[] = [];
    let raf = 0;
    let width = 0;
    let height = 0;

    const seed = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      width = canvas.clientWidth;
      height = canvas.clientHeight;
      canvas.width = width * dpr;
      canvas.height = height * dpr;
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

      const count = Math.max(
        30,
        Math.min(110, Math.round(((width * height) / 16000) * density)),
      );
      motes = Array.from({ length: count }, () => ({
        x: Math.random() * width,
        y: Math.random() * height,
        r: 0.6 + Math.random() * 1.7,
        vx: (Math.random() - 0.5) * 0.12,
        vy: -(0.03 + Math.random() * 0.1),
        baseAlpha: 0.12 + Math.random() * 0.4,
        phase: Math.random() * Math.PI * 2,
        twinkle: 0.4 + Math.random() * 1.2,
        ember: Math.random() < 0.16,
      }));
    };

    const draw = (t: number) => {
      ctx.clearRect(0, 0, width, height);
      for (const m of motes) {
        const flicker = 0.65 + 0.35 * Math.sin(t * 0.001 * m.twinkle + m.phase);
        const fade = 1 - (m.y / height) * 0.55;
        const alpha = m.baseAlpha * flicker * fade;
        ctx.beginPath();
        ctx.arc(m.x, m.y, m.r, 0, Math.PI * 2);
        ctx.fillStyle = `rgba(${m.ember ? EMBER : FOG}, ${alpha.toFixed(3)})`;
        ctx.fill();
      }
    };

    const step = (t: number) => {
      for (const m of motes) {
        m.x += m.vx + Math.sin(t * 0.0004 + m.phase) * 0.05;
        m.y += m.vy;
        if (m.y < -4) {
          m.y = height + 4;
          m.x = Math.random() * width;
        }
        if (m.x < -4) m.x = width + 4;
        if (m.x > width + 4) m.x = -4;
      }
      draw(t);
      raf = requestAnimationFrame(step);
    };

    seed();
    if (reducedMotion) {
      draw(0);
    } else {
      raf = requestAnimationFrame(step);
    }

    const onResize = () => {
      seed();
      if (reducedMotion) draw(0);
    };
    window.addEventListener("resize", onResize);
    return () => {
      cancelAnimationFrame(raf);
      window.removeEventListener("resize", onResize);
    };
  }, [density]);

  return (
    <canvas
      ref={canvasRef}
      aria-hidden="true"
      className="pointer-events-none absolute inset-0 h-full w-full [mask-image:linear-gradient(to_bottom,black_60%,transparent)]"
    />
  );
}
