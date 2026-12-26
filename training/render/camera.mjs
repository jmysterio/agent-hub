// Photographs rendered slides, and moves the camera closer to the part of a diagram a slide is about.
// Usage: node camera.mjs job.json, with { browser, html, fonts (folders), folder, scale, most, text, font, frames, shots: [{ from: [nodes], to: [nodes] }] }.
// Writes state-01.png for each slide, and move-01-001.png onwards for each frame of a slide whose camera isn't at rest.
import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { pathToFileURL } from "node:url";
import { launch } from "./browser.mjs";

const job = JSON.parse(await readFile(process.argv[2], "utf8"));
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
  if (count !== job.shots.length) throw new Error(`Marp made ${count} slides for ${job.shots.length} pictures.`);

  for (const [index, shot] of job.shots.entries()) {
    // Only this slide on the page, so it fills the window. A slide below the window's edge photographs black.
    await page.evaluate((number) => {
      document.querySelectorAll("section").forEach((section, n) => {
        section.closest("svg[data-marpit-svg]").style.display = n === number ? "block" : "none";
      });
    }, index);
    const photograph = (name) => page.screenshot({ path: join(job.folder, name), optimizeForSpeed: true });
    await photograph(`state-${two(index + 1)}.png`);

    // Where the camera stands to see these nodes: closer, but with all of them in view, and never past the diagram's edge.
    const stand = (nodes) => page.evaluate(({ number, nodes, scale, most, text, font }) => {
      const svg = document.querySelectorAll("section")[number].querySelector(".diagram svg");
      const rest = { zoom: 1, x: 0, y: 0 };
      if (!svg || !nodes.length) return rest;
      const area = svg.getBoundingClientRect();
      const boxes = nodes.map((node) => svg.querySelector(`[id^="${svg.id}-flowchart-${node}-"]`).getBoundingClientRect());
      const left = Math.min(...boxes.map((b) => b.left)) - area.left;
      const top = Math.min(...boxes.map((b) => b.top)) - area.top;
      const wide = Math.max(...boxes.map((b) => b.right)) - area.left - left;
      const high = Math.max(...boxes.map((b) => b.bottom)) - area.top - top;
      const wanted = Math.min(most, Math.max(scale, text / (font * svg.getScreenCTM().a)));
      const zoom = Math.max(1, Math.min(wanted, area.width / wide, area.height / high));
      const middle = (start, length, room) => Math.min(0, Math.max(room - room * zoom, room / 2 - (start + length / 2) * zoom));
      return { zoom, x: middle(left, wide, area.width), y: middle(top, high, area.height) };
    }, { number: index, nodes, scale: job.scale, most: job.most, text: job.text, font: job.font });

    const from = await stand(shot.from);
    const to = await stand(shot.to);
    if (from.zoom === 1 && to.zoom === 1) continue;
    const still = JSON.stringify(from) === JSON.stringify(to);
    const last = still ? 0 : job.frames;
    for (let frame = 0; frame <= last; frame += 1) {
      const done = still ? 1 : (1 - Math.cos((Math.PI * frame) / last)) / 2;
      const [zoom, x, y] = ["zoom", "x", "y"].map((key) => from[key] + (to[key] - from[key]) * done);
      await page.evaluate(({ number, zoom, x, y }) => {
        document.querySelectorAll("section")[number].querySelector(".diagram svg").style.transform = `translate(${x}px, ${y}px) scale(${zoom})`;
      }, { number: index, zoom, x, y });
      await photograph(`move-${two(index + 1)}-${String(frame + 1).padStart(3, "0")}.png`);
    }
  }
} finally {
  await browser.close();
}
