#!/usr/bin/env node
/**
 * Makes the layered vector logo mark for the opening animation (step 1 of the launch-intro plan, 9 Dec 2026).
 *
 *     node Tools/brand/make_logo_mark.js [out folder]      (default: Tools/brand/logo-mark)
 *
 * The emblem of the raster logo (infinity ribbon, speed lines, crosshair, clay) traced as vector shapes in the
 * coordinates of the 1600 x 800 source (`logo.jpeg`), one group per animation layer. The edge points below were read
 * from the source with a pixel scan (blue, orange and grey runs per column and row) and are joined with Catmull-Rom
 * curves, so a shape is changed by moving its points, not by editing path strings.
 *
 * Writes:
 *   logo-mark.svg          the emblem for a light ground, every layer and guide path with an id
 *   logo-mark-dark.svg     the same for a dark ground (only the crosshair colour changes, as in the dark PNG)
 *   logo-mark-intro.svg    the emblem with the caption, laid out as the last frame of the animation
 *   logo-mark.json         every layer as path data plus the colours and the caption
 * and, with no out folder given, the drawing data of both apps:
 *   ligowsky_flutter/packages/trap_design/lib/src/logo_mark_data.g.dart     (LogoMarkPainter)
 *   Packages/TrapDesign/Sources/TrapDesign/LogoMarkData.generated.swift      (LogoMark)
 *
 * The wordmark ("LIGOWSKY LAB") is not traced: it stays the raster image. The caption is text, drawn by the app in
 * its own font (Inter SemiBold), so it stays sharp at every text size; the SVG uses Inter when installed.
 */
'use strict';
const fs = require('fs');
const path = require('path');

// ---------------------------------------------------------------- geometry helpers

const r1 = (v) => Math.round(v * 10) / 10;
const pt = ([x, y]) => `${r1(x)} ${r1(y)}`;

/** Smooth open curve through points (Catmull-Rom as cubic Béziers); returns segments after the first point. */
function smooth(points) {
  let d = '';
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[Math.max(0, i - 1)];
    const p1 = points[i];
    const p2 = points[i + 1];
    const p3 = points[Math.min(points.length - 1, i + 2)];
    const c1 = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6];
    const c2 = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6];
    d += ` C${pt(c1)} ${pt(c2)} ${pt(p2)}`;
  }
  return d;
}

/** Closed shape from edges; each edge is smoothed, edges are joined by straight lines (sharp tips). */
function shape(...edges) {
  let d = `M${pt(edges[0][0])}`;
  edges.forEach((edge, i) => {
    if (i > 0) d += ` L${pt(edge[0])}`;
    d += smooth(edge);
  });
  return d + ' Z';
}

/** Open smooth path (a guide for trimming or motion). */
function line(points) {
  return `M${pt(points[0])}${smooth(points)}`;
}

/** Tapered streak: a centre line with a width per point, as a closed outline. */
function streak(center, widths) {
  const left = [];
  const right = [];
  center.forEach((p, i) => {
    const a = center[Math.max(0, i - 1)];
    const b = center[Math.min(center.length - 1, i + 1)];
    const dx = b[0] - a[0];
    const dy = b[1] - a[1];
    const len = Math.hypot(dx, dy) || 1;
    const nx = -dy / len;
    const ny = dx / len;
    const h = widths[i] / 2;
    left.push([p[0] + nx * h, p[1] + ny * h]);
    right.push([p[0] - nx * h, p[1] - ny * h]);
  });
  return shape(left, right.reverse());
}

/** Arc of a circle between two angles in degrees (0 = right, clockwise, SVG y down). */
function arc(cx, cy, r, from, to) {
  const rad = (a) => (a * Math.PI) / 180;
  const p = (a) => [cx + r * Math.cos(rad(a)), cy + r * Math.sin(rad(a))];
  const large = to - from > 180 ? 1 : 0;
  return `M${pt(p(from))} A${r} ${r} 0 ${large} 1 ${pt(p(to))}`;
}

/** Ellipse as a path (two arcs), rotated by deg about its centre. */
function ellipse(cx, cy, rx, ry, deg) {
  const t = (deg * Math.PI) / 180;
  const ax = [cx + rx * Math.cos(t), cy + rx * Math.sin(t)];
  const bx = [cx - rx * Math.cos(t), cy - rx * Math.sin(t)];
  return `M${pt(ax)} A${rx} ${ry} ${deg} 1 1 ${pt(bx)} A${rx} ${ry} ${deg} 1 1 ${pt(ax)} Z`;
}

// ---------------------------------------------------------------- the emblem, in source coordinates

// Infinity ribbon, left lobe, blue outer face: outer edge from the crossing round the lobe, then the inner edge back.
const blueOuter = [
  [818, 258], [790, 243], [750, 219], [710, 198], [670, 182], [630, 171], [590, 162], [550, 157], [490, 157],
  [450, 163], [410, 176], [370, 194], [330, 218], [295, 250], [268, 283], [251, 318], [245, 352], [250, 388],
  [268, 418], [295, 442], [330, 461], [380, 476], [440, 482], [500, 480], [555, 472], [605, 460], [655, 443],
  [705, 419], [750, 394], [790, 381], [830, 372], [870, 375], [900, 388], [930, 406], [950, 420],
];
const blueInner = [
  [937, 394], [905, 372], [880, 359], [850, 353], [800, 353], [750, 358], [710, 371], [650, 394], [590, 414],
  [530, 426], [470, 434], [420, 436], [375, 430], [340, 415], [318, 392], [308, 362], [312, 330], [325, 302],
  [345, 280], [372, 264], [400, 258], [430, 256], [460, 242], [490, 226], [530, 228], [570, 224], [610, 223],
  [650, 226], [690, 235], [730, 247], [770, 259], [805, 266],
];

// Left lobe, orange inner face (the twist shows orange inside the lobe): a crescent from the top tip to the bottom tip.
const orangeInnerOuter = [
  [458, 256], [430, 259], [400, 265], [372, 277], [346, 298], [326, 325], [312, 352], [307, 382], [313, 410],
  [330, 432], [352, 440], [382, 430], [412, 418], [450, 426], [490, 431], [530, 428], [566, 426],
];
const orangeInnerInner = [
  [566, 424], [530, 421], [490, 418], [450, 407], [425, 394], [405, 375], [396, 350], [397, 320], [405, 295],
  [420, 277], [440, 264], [458, 256],
];

// Right lobe, orange: from the crossing down under the clay, round the right and up to the tip behind the crosshair.
const rightOuter = [
  [882, 342], [930, 365], [960, 386], [985, 410], [1010, 445], [1050, 462], [1090, 472], [1130, 478], [1170, 480],
  [1210, 476], [1250, 467], [1285, 452], [1315, 434], [1340, 412], [1358, 385], [1367, 355], [1363, 328],
  [1353, 310], [1342, 300],
];
const rightInner = [
  [1336, 304], [1334, 325], [1328, 347], [1312, 375], [1290, 393], [1265, 405], [1230, 414], [1190, 419],
  [1150, 419], [1110, 412], [1070, 398], [1035, 382], [1000, 367], [965, 350], [930, 337], [900, 334], [885, 338],
];

// The ribbon's upper strand from the crossing into the clay.
const upperStrand = {
  center: [[818, 341], [830, 335], [870, 326], [910, 315], [950, 308], [1000, 302]],
  widths: [1, 13, 16, 12, 11, 12],
};

// Speed lines, tip first, ending under the clay.
const speedLines = [
  {
    id: 'speed-a',
    center: [[845, 232], [870, 224], [890, 218], [910, 213], [930, 210], [950, 206], [970, 205], [1000, 203]],
    widths: [0, 6, 7, 9, 10, 11, 12, 12],
  },
  {
    id: 'speed-b',
    center: [[556, 377], [570, 371], [610, 353], [650, 336], [690, 321], [730, 304], [770, 290], [810, 277],
      [830, 270], [870, 259], [910, 249], [970, 237], [1000, 233]],
    widths: [0, 3, 7, 9, 12, 13, 13, 14, 15, 16, 16, 19, 20],
  },
  {
    id: 'speed-c',
    center: [[662, 355], [690, 346], [710, 340], [750, 327], [790, 314], [830, 303], [870, 293], [910, 284],
      [950, 277], [1000, 272]],
    widths: [0, 4, 7, 10, 13, 17, 19, 21, 22, 24],
  },
];

// Crosshair: ring with a gap at each tick, and three ticks (the left one is under the clay, as in the source).
const RING = { cx: 1155, cy: 246, r: 152, width: 10, gap: 7 };
const TICK_WIDTH = 9;
const ticks = [
  { id: 'tick-top', x1: 1156.5, y1: 56, x2: 1156.5, y2: 132 },
  { id: 'tick-right', x1: 1288, y1: 244.5, x2: 1368, y2: 244.5 },
  { id: 'tick-bottom', x1: 1156.5, y1: 342, x2: 1156.5, y2: 412 },
];

// Clay: rim (the edge seen below the face), face, dome ring and dome top, all tilted with the flight.
const CLAY = { cx: 1136, cy: 253, tilt: -16 };
const clayParts = [
  { id: 'clay-rim', e: [1136, 254, 150, 85, -16], fill: 'url(#lm-clay-rim)' },
  { id: 'clay-face', e: [1142, 241, 145, 75, -16], fill: 'url(#lm-clay-face)' },
  { id: 'clay-dome', e: [1170, 214, 92, 44, -16], fill: 'url(#lm-clay-dome)', stroke: true },
  { id: 'clay-top', e: [1184, 203, 52, 24, -16], fill: 'url(#lm-clay-top)', stroke: true },
].map((p) => ({ ...p, d: ellipse(...p.e) }));

// Guides: not drawn. The loop is revealed by trimming guide-loop (a thick stroke used as a mask); the clay rides
// guide-flight from the left lobe to its place in the crosshair.
const guideLoop = [
  [815, 262], [760, 232], [700, 210], [640, 192], [560, 178], [480, 181], [410, 198], [345, 233], [320, 272],
  [305, 330], [312, 385], [335, 425], [350, 452], [420, 461], [500, 456], [580, 440], [650, 420], [720, 395],
  [790, 372], [850, 365], [905, 372], [955, 398], [1005, 428], [1060, 442], [1130, 449], [1200, 448], [1260, 438],
  [1310, 415], [1345, 380], [1352, 340], [1340, 305],
];
const guideFlight = [[556, 377], [700, 317], [830, 270], [970, 240], [1136, 250]];

// ---------------------------------------------------------------- colours (logo only, as in the raster logo)

const COLOURS = {
  blue: ['#0B4F6E', '#0E86A8', '#14B4CF', '#0A6A8C'],
  orange: ['#FA9C08', '#FE5802', '#D63A00'],
  clayFace: ['#FDA43A', '#F97316', '#EA580C'],
  clayRim: ['#C2410C', '#8A2C06'],
  clayDome: ['#FB923C', '#EA580C'],
  clayTop: ['#FDBA74', '#F97316'],
  clayGroove: '#B4400C',
  crosshairLight: '#3A4048',
  crosshairDark: '#C7CDD3',
  captionLight: '#2E3A46',
  captionDark: '#E6EAEE',
  captionDot: '#FE5802',
};

const CAPTION = {
  words: ['Precision', 'Performance', 'Intelligence'],
  separator: '•',
  font: 'Inter SemiBold',
  tracking: 0.12, // em (0.18 in the raster logo is too wide for one line on a phone)
  uppercase: true,
};

// ---------------------------------------------------------------- build

function layers() {
  return {
    loop: [
      { id: 'loop-blue', d: shape(blueOuter, blueInner), fill: 'url(#lm-blue)' },
      { id: 'loop-orange-inner', d: shape(orangeInnerOuter, orangeInnerInner), fill: 'url(#lm-orange)' },
      { id: 'loop-right', d: shape(rightOuter, rightInner), fill: 'url(#lm-orange)' },
      { id: 'loop-upper-strand', d: streak(upperStrand.center, upperStrand.widths), fill: 'url(#lm-orange)' },
    ],
    speedLines: speedLines.map((s) => ({ id: s.id, d: streak(s.center, s.widths), fill: 'url(#lm-orange)' })),
    crosshair: [
      ...[[-90 + RING.gap, 0 - RING.gap], [0 + RING.gap, 90 - RING.gap], [90 + RING.gap, 180 - RING.gap],
        [180 + RING.gap, 270 - RING.gap]].map(([a, b], i) => ({
        id: `ring-${i + 1}`, d: arc(RING.cx, RING.cy, RING.r, a, b), stroke: RING.width, a: [RING.cx, RING.cy, RING.r, a, b],
      })),
      ...ticks.map((t) => ({ id: t.id, d: `M${t.x1} ${t.y1} L${t.x2} ${t.y2}`, stroke: TICK_WIDTH, l: [t.x1, t.y1, t.x2, t.y2] })),
    ],
    clay: clayParts,
    guides: [
      { id: 'guide-loop', d: line(guideLoop) },
      { id: 'guide-flight', d: line(guideFlight) },
    ],
  };
}

// Linear gradients in source coordinates: id, from, to, colours.
const GRADIENTS = [
  { id: 'lm-blue', dart: 'blue', from: [250, 160], to: [950, 470], colours: COLOURS.blue },
  { id: 'lm-orange', dart: 'orange', from: [300, 250], to: [1370, 480], colours: COLOURS.orange },
  { id: 'lm-clay-face', dart: 'clayFace', from: [1230, 170], to: [1030, 320], colours: COLOURS.clayFace },
  { id: 'lm-clay-rim', dart: 'clayRim', from: [1250, 230], to: [1000, 340], colours: COLOURS.clayRim },
  { id: 'lm-clay-dome', dart: 'clayDome', from: [1220, 175], to: [1100, 255], colours: COLOURS.clayDome },
  { id: 'lm-clay-top', dart: 'clayTop', from: [1210, 185], to: [1150, 225], colours: COLOURS.clayTop },
];

function defs() {
  const stops = (cs) => cs.map((c, i) => `<stop offset="${r1(i / (cs.length - 1))}" stop-color="${c}"/>`).join('');
  return `<defs>\n${GRADIENTS.map((g) => `    <linearGradient id="${g.id}" gradientUnits="userSpaceOnUse" x1="${g.from[0]}" y1="${g.from[1]}" x2="${g.to[0]}" y2="${g.to[1]}">${stops(g.colours)}</linearGradient>`).join('\n')}\n  </defs>`;
}

function svg({ dark = false, caption = false } = {}) {
  const L = layers();
  const ink = dark ? COLOURS.crosshairDark : COLOURS.crosshairLight;
  const fillPath = (p) => `<path id="${p.id}" d="${p.d}" fill="${p.fill}"${p.stroke === true
    ? ` stroke="${COLOURS.clayGroove}" stroke-width="3"` : ''}/>`;
  const strokePath = (p) => `<path id="${p.id}" d="${p.d}" fill="none" stroke="${ink}" stroke-width="${p.stroke}" stroke-linecap="butt"/>`;
  const vb = caption ? '220 40 1170 560' : '220 40 1170 460';
  let out = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${vb}" width="1170" height="${caption ? 560 : 460}">
  <title>LIGOWSKY LAB logo mark${dark ? ' (dark ground)' : ''}</title>
  ${defs()}
  <g id="layer-loop">${L.loop.map(fillPath).join('')}</g>
  <g id="layer-speed-lines">${L.speedLines.map(fillPath).join('')}</g>
  <g id="layer-crosshair">${L.crosshair.map(strokePath).join('')}</g>
  <g id="layer-clay">${L.clay.map(fillPath).join('')}</g>
  <g id="guides" display="none">${L.guides.map((g) => `<path id="${g.id}" d="${g.d}" fill="none" stroke="#f0f" stroke-width="4"/>`).join('')}</g>`;
  if (caption) {
    const text = dark ? COLOURS.captionDark : COLOURS.captionLight;
    const words = CAPTION.words.map((w) => w.toUpperCase());
    const tspans = words.map((w, i) => `${i ? `<tspan fill="${COLOURS.captionDot}"> ${CAPTION.separator} </tspan>` : ''}<tspan id="caption-${w.toLowerCase()}">${w}</tspan>`).join('');
    out += `
  <g id="layer-caption">
    <text x="805" y="555" text-anchor="middle" font-family="Inter, 'Helvetica Neue', Arial, sans-serif" font-weight="600" font-size="36" letter-spacing="${CAPTION.tracking}em" fill="${text}">${tspans}</text>
  </g>`;
  }
  return out + '\n</svg>\n';
}

function json() {
  const L = layers();
  return {
    about: 'LIGOWSKY LAB logo mark, generated by Tools/brand/make_logo_mark.js. Do not edit by hand.',
    frame: { x: 220, y: 40, width: 1170, height: 460, source: 'logo.jpeg 1600 x 800' },
    layers: L,
    ring: RING,
    clay: CLAY,
    colours: COLOURS,
    caption: CAPTION,
    order: ['loop', 'speedLines', 'crosshair', 'clay'],
  };
}

// ---------------------------------------------------------------- Dart (trap_design/lib/src/logo_mark_data.g.dart)

const num = (v) => {
  const t = r1(v).toString();
  return t.includes('.') ? t : `${t}.0`;
};
const colour = (hex) => `Color(0xFF${hex.slice(1).toUpperCase()})`;

/** The commands of an SVG path made of M, L, C and Z only, as [letter, numbers]. */
function pathCommands(d) {
  const tokens = d.match(/[MLCZ]|-?\d+(?:\.\d+)?/g);
  const arity = { M: 2, L: 2, C: 6, Z: 0 };
  const out = [];
  for (let i = 0; i < tokens.length;) {
    const c = tokens[i++];
    if (!(c in arity)) throw new Error(`unexpected ${c} in path`);
    out.push([c, tokens.slice(i, (i += arity[c])).map(Number)]);
  }
  return out;
}

/** Dart path expression for an SVG path. */
function dartPath(d) {
  const call = { M: 'moveTo', L: 'lineTo', C: 'cubicTo' };
  return 'Path()' + pathCommands(d)
    .map(([c, n]) => (c === 'Z' ? '..close()' : `..${call[c]}(${n.map(num).join(', ')})`))
    .join('');
}

function dart() {
  const L = layers();
  const fillName = (url) => GRADIENTS.find((g) => `url(#${g.id})` === url).dart;
  const shapeLine = (s) => {
    const body = s.e ? `_ellipse(${s.e.map(num).join(', ')})` : dartPath(s.d);
    return `  _Shape('${s.id}', _LogoFill.${fillName(s.fill)}, ${body}${s.stroke === true ? ', groove: true' : ''}),`;
  };
  const ring = L.crosshair.filter((c) => c.a);
  const tick = L.crosshair.filter((c) => c.l);
  return `// GENERATED by Tools/brand/make_logo_mark.js from the traced logo (ADR-029). Do not edit: change the points in
// the script and run \`node Tools/brand/make_logo_mark.js\`.
// dart format off
part of 'logo_mark.dart';

/// The drawing's frame in source coordinates (logo.jpeg, 1600 x 800).
const Rect _frame = Rect.fromLTWH(${[220, 40, 1170, 460].map(num).join(', ')});

/// The ribbon, drawn on along [_guideLoop].
final List<_Shape> _loop = [
${L.loop.map(shapeLine).join('\n')}
];

/// The speed lines behind the clay.
final List<_Shape> _speedLines = [
${L.speedLines.map(shapeLine).join('\n')}
];

/// The clay, bottom to top.
final List<_Shape> _clay = [
${L.clay.map(shapeLine).join('\n')}
];

/// The crosshair ring, as arcs between the ticks: centre x, centre y, radius, from, to (degrees, clockwise from 3 o'clock).
const List<List<double>> _ringArcs = [
${ring.map((c) => `  [${c.a.map(num).join(', ')}],`).join('\n')}
];

/// The crosshair ticks: x1, y1, x2, y2.
const List<List<double>> _ticks = [
${tick.map((c) => `  [${c.l.map(num).join(', ')}],`).join('\n')}
];

const double _ringWidth = ${num(RING.width)};
const double _tickWidth = ${num(TICK_WIDTH)};
const Offset _ringCentre = Offset(${num(RING.cx)}, ${num(RING.cy)});
const Offset _clayCentre = Offset(${num(CLAY.cx)}, ${num(CLAY.cy)});

/// The path the loop is drawn along (a thick stroke of it masks the ribbon).
final Path _guideLoop = ${dartPath(line(guideLoop))};

/// The path the clay flies along, ending at [_clayCentre].
final Path _guideFlight = ${dartPath(line(guideFlight))};

/// Linear gradients of the fills, in source coordinates.
const Map<_LogoFill, _Gradient> _gradients = {
${GRADIENTS.map((g) => `  _LogoFill.${g.dart}: _Gradient(Offset(${g.from.map(num).join(', ')}), Offset(${g.to.map(num).join(', ')}), [${g.colours.map(colour).join(', ')}]),`).join('\n')}
};

const Color _grooveColour = ${colour(COLOURS.clayGroove)};
const Color _crosshairLight = ${colour(COLOURS.crosshairLight)};
const Color _crosshairDark = ${colour(COLOURS.crosshairDark)};
const Color _captionLight = ${colour(COLOURS.captionLight)};
const Color _captionDark = ${colour(COLOURS.captionDark)};
const Color _captionDot = ${colour(COLOURS.captionDot)};

/// The caption words, in the order they appear.
const List<String> _captionWords = [${CAPTION.words.map((w) => `'${w}'`).join(', ')}];

/// Letter spacing of the caption, in em.
const double _captionTracking = ${CAPTION.tracking};
`;
}

// ---------------------------------------------------------------- Swift (TrapDesign/LogoMarkData.generated.swift)

/** Swift path ops for an SVG path. */
function swiftOps(d) {
  const ops = pathCommands(d).map(([c, n]) => (c === 'Z' ? '.z' : `.${c.toLowerCase()}(${n.map(r1).join(', ')})`));
  return `[${ops.join(', ')}]`;
}

function swift() {
  const L = layers();
  const fillName = (url) => GRADIENTS.find((g) => `url(#${g.id})` === url).dart;
  const hex = (c) => `0x${c.slice(1).toUpperCase()}`;
  const shapeLine = (s) => {
    const geo = s.e ? `.ellipse(${s.e.join(', ')})` : `.ops(${swiftOps(s.d)})`;
    return `        LogoShape(id: "${s.id}", fill: .${fillName(s.fill)}, geometry: ${geo}${s.stroke === true ? ', groove: true' : ''}),`;
  };
  const ring = L.crosshair.filter((c) => c.a);
  const tick = L.crosshair.filter((c) => c.l);
  return `// GENERATED by Tools/brand/make_logo_mark.js from the traced logo (ADR-029). Do not edit: change the points in
// the script and run \`node Tools/brand/make_logo_mark.js\`. The Dart twin is trap_design/lib/src/logo_mark_data.g.dart.
// swiftlint:disable all
import CoreGraphics

enum LogoMarkData {
    /// The drawing's frame in source coordinates (logo.jpeg, 1600 x 800).
    static let frame = CGRect(x: 220, y: 40, width: 1170, height: 460)

    /// The ribbon, drawn on along \`guideLoop\`.
    static let loop: [LogoShape] = [
${L.loop.map(shapeLine).join('\n')}
    ]

    /// The speed lines behind the clay.
    static let speedLines: [LogoShape] = [
${L.speedLines.map(shapeLine).join('\n')}
    ]

    /// The clay, bottom to top.
    static let clay: [LogoShape] = [
${L.clay.map(shapeLine).join('\n')}
    ]

    /// The crosshair ring, as arcs between the ticks: centre x, centre y, radius, from, to (degrees, clockwise from 3 o'clock).
    static let ringArcs: [[CGFloat]] = [
${ring.map((c) => `        [${c.a.join(', ')}],`).join('\n')}
    ]

    /// The crosshair ticks: x1, y1, x2, y2.
    static let ticks: [[CGFloat]] = [
${tick.map((c) => `        [${c.l.join(', ')}],`).join('\n')}
    ]

    static let ringWidth: CGFloat = ${RING.width}
    static let tickWidth: CGFloat = ${TICK_WIDTH}
    static let ringCentre = CGPoint(x: ${RING.cx}, y: ${RING.cy})
    static let clayCentre = CGPoint(x: ${CLAY.cx}, y: ${CLAY.cy})

    /// The path the loop is drawn along (a thick stroke of it masks the ribbon).
    static let guideLoop: [PathOp] = ${swiftOps(line(guideLoop))}

    /// The path the clay flies along, ending near \`clayCentre\`.
    static let guideFlight: [PathOp] = ${swiftOps(line(guideFlight))}

    /// Linear gradients of the fills, in source coordinates: from, to, colours.
    static let gradients: [LogoFill: LogoGradient] = [
${GRADIENTS.map((g) => `        .${g.dart}: LogoGradient(from: CGPoint(x: ${g.from[0]}, y: ${g.from[1]}), to: CGPoint(x: ${g.to[0]}, y: ${g.to[1]}), colours: [${g.colours.map(hex).join(', ')}]),`).join('\n')}
    ]

    static let grooveColour: UInt32 = ${hex(COLOURS.clayGroove)}
    static let crosshairLight: UInt32 = ${hex(COLOURS.crosshairLight)}
    static let crosshairDark: UInt32 = ${hex(COLOURS.crosshairDark)}
    static let captionLight: UInt32 = ${hex(COLOURS.captionLight)}
    static let captionDark: UInt32 = ${hex(COLOURS.captionDark)}
    static let captionDot: UInt32 = ${hex(COLOURS.captionDot)}

    /// The caption words, in the order they appear.
    static let captionWords = [${CAPTION.words.map((w) => `"${w}"`).join(', ')}]

    /// Letter spacing of the caption, in em.
    static let captionTracking: CGFloat = ${CAPTION.tracking}
}
`;
}

const out = process.argv[2] || path.join(__dirname, 'logo-mark');
const dartOut = process.argv[3] ||
  (process.argv[2] ? null : path.join(__dirname, '..', '..', 'ligowsky_flutter', 'packages', 'trap_design', 'lib', 'src', 'logo_mark_data.g.dart'));
fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(path.join(out, 'logo-mark.svg'), svg());
fs.writeFileSync(path.join(out, 'logo-mark-dark.svg'), svg({ dark: true }));
fs.writeFileSync(path.join(out, 'logo-mark-intro.svg'), svg({ caption: true }));
fs.writeFileSync(path.join(out, 'logo-mark.json'), JSON.stringify(json(), null, 1) + '\n');
if (dartOut) {
  fs.writeFileSync(dartOut, dart());
  console.log(`wrote ${dartOut}`);
}
if (!process.argv[2]) {
  const swiftOut = path.join(__dirname, '..', '..', 'Packages', 'TrapDesign', 'Sources', 'TrapDesign', 'LogoMarkData.generated.swift');
  fs.writeFileSync(swiftOut, swift());
  console.log(`wrote ${swiftOut}`);
}
console.log(`wrote logo-mark.svg, logo-mark-dark.svg, logo-mark-intro.svg, logo-mark.json in ${out}`);
