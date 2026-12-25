import puppeteer from "puppeteer";

process.on("uncaughtException", (problem) => {
  console.error(problem.message);
  process.exit(1);
});

export function launch(executablePath) {
  // Chrome's sandbox can't start as root on Linux, which is how cloud machines run. Everywhere else it stays on.
  const root = process.platform === "linux" && process.getuid() === 0;
  return puppeteer.launch({ executablePath, args: root ? ["--no-sandbox"] : [] });
}
