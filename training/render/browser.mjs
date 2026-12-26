import { sep } from "node:path";
import { fileURLToPath } from "node:url";
import puppeteer from "puppeteer";

process.on("uncaughtException", (problem) => {
  console.error(problem.message);
  process.exit(1);
});

const found = fileURLToPath(import.meta.resolve("puppeteer"));
const PACKAGES = found.slice(0, found.lastIndexOf("node_modules") + "node_modules".length);

function isOurs(address, folders) {
  const url = new URL(address);
  if (["data:", "blob:", "about:"].includes(url.protocol)) return true;
  // Mermaid's tool reads its own parts through this made-up address, and answers it itself. It never leaves the computer.
  if (url.origin === "https://mermaid-cli-intercept.invalid") return true;
  if (url.protocol !== "file:") return false;
  const path = fileURLToPath(url);
  return folders.some((folder) => path.startsWith(folder + sep));
}

/** A browser whose pages can load only these folders and the drawing packages. Everything a page asks for is checked.
 *  Sockets, pop-ups and early connections are never asked about, so web traffic also goes to a proxy that isn't there,
 *  and direct calls between browsers (WebRTC) may only use that proxy too. */
export async function launch(executablePath, folders) {
  // Chrome's sandbox can't start as root on Linux, which is how cloud machines run. Everywhere else it stays on.
  const root = process.platform === "linux" && process.getuid() === 0;
  const nowhere = ["--proxy-server=http://127.0.0.1:9", "--proxy-bypass-list=<-loopback>",
    "--force-webrtc-ip-handling-policy=disable_non_proxied_udp", "--webrtc-ip-handling-policy=disable_non_proxied_udp"];
  const browser = await puppeteer.launch({ executablePath, args: root ? ["--no-sandbox", ...nowhere] : nowhere });
  const open = browser.newPage.bind(browser);
  const close = browser.close.bind(browser);
  const refused = new Set();
  browser.newPage = async () => {
    const page = await open();
    await page.setRequestInterception(true);
    page.on("request", (request) => {
      if (isOurs(request.url(), [PACKAGES, ...folders])) return request.continue(undefined, 0);
      refused.add(request.url());
      return request.abort("blockedbyclient", 1000);
    });
    return page;
  };
  browser.close = async () => {
    await close();
    if (refused.size) throw new Error(`A picture asked for ${[...refused].join(", ")}. Slides may only use what the script names.`);
  };
  return browser;
}
