// Draws Mermaid sources as SVG, measured with the theme's own fonts.
// Usage: node diagram.mjs job.json, with { browser, fonts (a CSS file), config, id, diagrams: { "out.svg": "source" } }
import { readFile, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { pathToFileURL } from "node:url";
import { renderMermaid } from "@mermaid-js/mermaid-cli";
import { launch } from "./browser.mjs";

const job = JSON.parse(await readFile(process.argv[2], "utf8"));
const browser = await launch(job.browser, [dirname(job.fonts)]);
try {
  for (const [out, source] of Object.entries(job.diagrams)) {
    const { data } = await renderMermaid(browser, source, "svg", {
      backgroundColor: "transparent",
      mermaidConfig: job.config,
      customFontCSS: [{ cssUrl: pathToFileURL(job.fonts) }],
      fontEmbed: false,
      svgId: job.id,
    });
    await writeFile(out, data);
  }
} finally {
  await browser.close();
}
