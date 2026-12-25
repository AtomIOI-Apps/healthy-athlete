// node map.mjs out.png: the muscle groups on the resting body, from four sides.
import fs from 'node:fs';
import { load, skin } from './body.mjs';
import { Canvas } from './raster.mjs';
const body = load(), t = skin(body, null, 'map'), c = new Canvas(1800, 900);
[0, 60, 180, 240].forEach((yaw, i) => c.draw(t, { x: i * 450, y: 0, w: 450, h: 900, yaw, pitch: 4, center: [0, 0.9, 0], span: 1.9 }));
fs.writeFileSync(process.argv[2], c.png());
