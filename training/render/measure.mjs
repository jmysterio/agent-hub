// Looks at rendered slides the way a viewer would: what spills over, what is under the captions, what is too small.
// Usage: node measure.mjs job.json, with { browser, html, fonts (folders), band, minFont, families }. Prints one entry per slide.
import { readFile } from "node:fs/promises";
import { dirname } from "node:path";
import { pathToFileURL } from "node:url";
import { launch } from "./browser.mjs";

const job = JSON.parse(await readFile(process.argv[2], "utf8"));
const browser = await launch(job.browser, [dirname(job.html), ...job.fonts]);
try {
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(pathToFileURL(job.html).href, { waitUntil: "load" });
  const slides = await page.evaluate(async ({ band, minFont, families }) => {
    await Promise.all(Array.from(document.fonts, (font) => font.load()));
    await document.fonts.ready;
    const broken = new Set();
    for (const picture of document.querySelectorAll("img, image")) {
      const copy = new Image();
      copy.src = picture.href?.baseVal ?? picture.src;
      await copy.decode().catch(() => broken.add(picture));
    }
    return Array.from(document.querySelectorAll("section"), (section) => {
      const frame = section.getBoundingClientRect();
      const scale = frame.width / section.offsetWidth;
      const inside = (rect) => ({
        left: (rect.left - frame.left) / scale,
        top: (rect.top - frame.top) / scale,
        right: (rect.right - frame.left) / scale,
        bottom: (rect.bottom - frame.top) / scale,
      });
      const width = section.offsetWidth;
      const bottom = section.offsetHeight - band;
      const problems = new Set();

      const walker = document.createTreeWalker(section, NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) {
        const node = walker.currentNode;
        const element = node.parentElement;
        const text = node.textContent.trim();
        if (!text || element.closest("style, title, desc")) continue;
        const words = text.length > 40 ? `${text.slice(0, 40)}...` : text;
        const range = document.createRange();
        range.selectNodeContents(node);
        const at = inside(range.getBoundingClientRect());
        if (at.bottom > bottom + 1) problems.add(`"${words}" is in the space kept for captions, or below the slide`);
        else if (at.left < -1 || at.top < -1 || at.right > width + 1) problems.add(`"${words}" runs off the slide`);
        for (let box = element; box !== section; box = box.parentElement) {
          if (!(box instanceof HTMLElement) || getComputedStyle(box).overflow === "visible") continue;
          const edge = inside(box.getBoundingClientRect());
          if (at.right > edge.right + 1 || at.bottom > edge.bottom + 1) problems.add(`"${words}" is cut off by its box`);
        }
        const style = getComputedStyle(element);
        // A diagram's labels sit in its SVG, which is scaled to fit, so they can end up smaller than their font size.
        const svg = element instanceof SVGElement ? element : element.closest("foreignObject");
        const drawn = svg ? svg.getScreenCTM().a / scale : 1;
        const size = parseFloat(style.fontSize) * drawn;
        if (size < minFont - 0.05) problems.add(`"${words}" is ${size.toFixed(1)} px, and the smallest allowed is ${minFont}`);
        const family = style.fontFamily.split(",")[0].replace(/["']/g, "").trim();
        if (!families.includes(family)) problems.add(`"${words}" uses the font ${family}`);
      }
      for (const box of section.querySelectorAll("svg:not(svg svg), img, .panel")) {
        const at = inside(box.getBoundingClientRect());
        if (at.bottom > bottom + 1 || at.right > width + 1) problems.add(`A ${box.tagName.toLowerCase()} doesn't fit on the slide`);
      }
      for (const image of section.querySelectorAll("img")) {
        if (!image.naturalWidth) problems.add("A picture didn't load");
      }
      for (const picture of section.querySelectorAll("img, image")) {
        if (broken.has(picture)) problems.add("The browser can't draw one of its pictures");
      }
      return { problems: [...problems], text: section.textContent };
    });
  }, job);
  const missing = await page.evaluate(() => Array.from(document.fonts).filter((f) => f.status === "error").map((f) => f.family));
  if (missing.length) throw new Error(`These fonts didn't load: ${missing.join(", ")}`);
  console.log(JSON.stringify({ browser: await browser.version(), slides }));
} finally {
  await browser.close();
}
