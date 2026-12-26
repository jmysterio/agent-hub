// Photographs rendered slides, and moves the camera closer to the part of a diagram or screenshot a slide is about.
// Usage: node camera.mjs job.json, with { browser, html, fonts (folders), folder, scale, most, text, font, sharpest, frames, closer }.
// `closer` has one entry per slide: { nodes: [...] } in a diagram, { part: { x, y, w, h } } in a screenshot, or null.
// Writes state-01.png for each slide, and move-01-001.png onwards for the way there. The way back is the same, reversed.
import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { pathToFileURL } from "node:url";
import { launch } from "./browser.mjs";

const job = JSON.parse(await readFile(process.argv[2], "utf8"));
const WORTH_IT = 1.08; // a smaller move looks like a mistake
const two = (number) => String(number).padStart(2, "0");
const browser = await launch(job.browser, [dirname(job.html), ...job.fonts]);
try {
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(pathToFileURL(job.html).href, { waitUntil: "load" });
  await page.evaluate(async () => {
    await Promise.all(Array.from(document.fonts, (font) => font.load()));
    await document.fonts.ready;
  });
  const count = await page.evaluate(() => document.querySelectorAll("section").length);
  if (count !== job.closer.length) throw new Error(`Marp made ${count} slides for ${job.closer.length} pictures.`);

  for (const [index, closer] of job.closer.entries()) {
    // Only this slide on the page, so it fills the window. A slide below the window's edge photographs black.
    await page.evaluate((number) => {
      document.querySelectorAll("section").forEach((section, n) => {
        section.closest("svg[data-marpit-svg]").style.display = n === number ? "block" : "none";
      });
    }, index);
    const photograph = (name) => page.screenshot({ path: join(job.folder, name), optimizeForSpeed: true });
    await photograph(`state-${two(index + 1)}.png`);

    // Where the camera goes: close enough to read, with everything it's about in view. It never leaves a diagram's edge.
    const to = await page.evaluate(({ number, closer, scale, most, text, font, sharpest }) => {
      const svg = document.querySelectorAll("section")[number].querySelector(".diagram svg, .picture .shot");
      if (!svg || !closer) return null;
      const area = svg.getBoundingClientRect();
      const across = svg.getScreenCTM();
      const middle = (start, length, room, zoom) => room / 2 - (start + length / 2) * zoom;
      if (closer.part) {
        // The picture can be narrower than its box, so the room is the box around it.
        const room = svg.parentElement.getBoundingClientRect();
        const { x, y, w, h } = closer.part;
        const at = new DOMPoint(x, y).matrixTransform(across);
        const zoom = Math.max(1, Math.min(area.width / (w * across.a), area.height / (h * across.a), sharpest / across.a));
        return {
          zoom,
          x: middle(at.x - area.left, w * across.a, room.width, zoom) + room.left - area.left,
          y: middle(at.y - area.top, h * across.a, area.height, zoom),
        };
      }
      const boxes = closer.nodes.map((node) => svg.querySelector(`[id^="${svg.id}-flowchart-${node}-"]`).getBoundingClientRect());
      const left = Math.min(...boxes.map((b) => b.left)) - area.left;
      const top = Math.min(...boxes.map((b) => b.top)) - area.top;
      const wide = Math.max(...boxes.map((b) => b.right)) - area.left - left;
      const high = Math.max(...boxes.map((b) => b.bottom)) - area.top - top;
      const wanted = Math.min(most, Math.max(scale, text / (font * across.a)));
      const zoom = Math.max(1, Math.min(wanted, area.width / wide, area.height / high));
      const inside = (start, length, room) => Math.min(0, Math.max(room - room * zoom, middle(start, length, room, zoom)));
      return { zoom, x: inside(left, wide, area.width), y: inside(top, high, area.height) };
    }, { ...job, number: index, closer });
    if (!to || to.zoom < WORTH_IT) continue;

    for (let frame = 0; frame <= job.frames; frame += 1) {
      const done = (1 - Math.cos((Math.PI * frame) / job.frames)) / 2;
      await page.evaluate(({ number, zoom, x, y }) => {
        document.querySelectorAll("section")[number].querySelector(".diagram svg, .picture .shot").style.transform = `translate(${x}px, ${y}px) scale(${zoom})`;
      }, { number: index, zoom: 1 + (to.zoom - 1) * done, x: to.x * done, y: to.y * done });
      await photograph(`move-${two(index + 1)}-${String(frame + 1).padStart(3, "0")}.png`);
    }
  }
} finally {
  await browser.close();
}
