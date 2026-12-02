import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.resolve(__dirname, "..");
const DOCS_PATH = path.join(ROOT_DIR, "PROJECT_STRUCTURE.md");
const PORT = Number(process.env.PORT || 3000);

function escapeHtml(text) {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function renderInline(raw) {
  let html = escapeHtml(raw);
  html = html.replace(/`([^`]+)`/g, "<code>$1</code>");
  html = html.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
  html = html.replace(/\*([^*]+)\*/g, "<em>$1</em>");
  return html;
}

function renderMarkdown(md) {
  const lines = md.replace(/\r\n/g, "\n").split("\n");
  const out = [];
  let inCode = false;
  let codeLines = [];
  let inList = false;
  let listTag = "ul";
  let inTable = false;
  let tableHeaderDone = false;

  const closeList = () => {
    if (inList) {
      out.push(`</${listTag}>`);
      inList = false;
    }
  };

  const closeTable = () => {
    if (inTable) {
      out.push("</tbody></table>");
      inTable = false;
      tableHeaderDone = false;
    }
  };

  for (const line of lines) {
    if (line.trimStart().startsWith("```")) {
      closeList();
      closeTable();
      if (!inCode) {
        inCode = true;
        codeLines = [];
      } else {
        out.push(`<pre><code>${escapeHtml(codeLines.join("\n"))}</code></pre>`);
        inCode = false;
      }
      continue;
    }

    if (inCode) {
      codeLines.push(line);
      continue;
    }

    const trimmed = line.trim();

    if (trimmed === "") {
      closeList();
      closeTable();
      continue;
    }

    if (trimmed === "---") {
      closeList();
      closeTable();
      out.push("<hr>");
      continue;
    }

    if (trimmed.startsWith("|") && trimmed.endsWith("|")) {
      closeList();
      const cells = trimmed
        .slice(1, -1)
        .split("|")
        .map((c) => c.trim());
      if (cells.every((c) => /^:?-{3,}:?$/.test(c))) {
        tableHeaderDone = true;
        continue;
      }
      if (!inTable) {
        inTable = true;
        tableHeaderDone = false;
        out.push("<table><thead><tr>");
        out.push(cells.map((c) => `<th>${renderInline(c)}</th>`).join(""));
        out.push("</tr></thead><tbody>");
      } else {
        out.push("<tr>");
        out.push(cells.map((c) => `<td>${renderInline(c)}</td>`).join(""));
        out.push("</tr>");
      }
      continue;
    } else {
      closeTable();
    }

    const headingMatch = /^(#{1,3})\s+(.*)$/.exec(trimmed);
    if (headingMatch) {
      closeList();
      const level = headingMatch[1].length;
      out.push(`<h${level}>${renderInline(headingMatch[2])}</h${level}>`);
      continue;
    }

    if (trimmed.startsWith("> ")) {
      closeList();
      out.push(`<blockquote class="callout">${renderInline(trimmed.slice(2))}</blockquote>`);
      continue;
    }

    const ulMatch = /^[-*]\s+(.*)$/.exec(trimmed);
    const olMatch = /^\d+\.\s+(.*)$/.exec(trimmed);
    if (ulMatch || olMatch) {
      const nextTag = ulMatch ? "ul" : "ol";
      if (!inList || listTag !== nextTag) {
        closeList();
        listTag = nextTag;
        inList = true;
        out.push(`<${listTag}>`);
      }
      out.push(`<li>${renderInline(ulMatch ? ulMatch[1] : olMatch[1])}</li>`);
      continue;
    }

    closeList();
    out.push(`<p>${renderInline(trimmed)}</p>`);
  }

  closeList();
  closeTable();
  if (inCode) {
    out.push(`<pre><code>${escapeHtml(codeLines.join("\n"))}</code></pre>`);
  }
  return out.join("\n");
}

function buildPage(markdown) {
  const body = renderMarkdown(markdown);
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Auric — Native iOS Project Structure</title>
  <meta name="description" content="Project structure and build documentation for Auric, a native SwiftUI iOS lossless music player." />
  <style>
    :root {
      color-scheme: light dark;
      --bg: #ffffff;
      --fg: #1d1d1f;
      --muted: #6e6e73;
      --surface: #f5f5f7;
      --border: #d2d2d7;
      --accent: #fa243c;
      --callout-bg: rgba(250, 36, 60, 0.08);
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0c0c0e;
        --fg: #f5f5f7;
        --muted: #98989d;
        --surface: #1c1c1e;
        --border: #2c2c2e;
        --callout-bg: rgba(250, 36, 60, 0.14);
      }
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 40px 24px 72px;
      background: var(--bg);
      color: var(--fg);
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Segoe UI", Roboto, sans-serif;
      font-size: 15px;
      line-height: 1.6;
    }
    main {
      max-width: 860px;
      margin: 0 auto;
    }
    header.meta {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 12px;
      flex-wrap: wrap;
      padding-bottom: 16px;
      margin-bottom: 24px;
      border-bottom: 1px solid var(--border);
      font-size: 13px;
      color: var(--muted);
    }
    header.meta a {
      color: var(--accent);
      text-decoration: none;
      font-weight: 600;
    }
    h1 { font-size: 28px; letter-spacing: -0.02em; margin: 0 0 18px; }
    h2 { font-size: 20px; letter-spacing: -0.01em; margin: 34px 0 12px; padding-bottom: 6px; border-bottom: 1px solid var(--border); }
    h3 { font-size: 16px; margin: 22px 0 8px; }
    p { margin: 0 0 12px; }
    ul, ol { margin: 0 0 14px; padding-left: 22px; }
    li { margin: 4px 0; }
    hr { border: 0; border-top: 1px solid var(--border); margin: 28px 0; }
    blockquote.callout {
      margin: 18px 0 22px;
      padding: 14px 16px;
      border-left: 4px solid var(--accent);
      background: var(--callout-bg);
      border-radius: 0 10px 10px 0;
      font-size: 14px;
    }
    code {
      font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      font-size: 0.88em;
      background: var(--surface);
      padding: 2px 6px;
      border-radius: 5px;
    }
    pre {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 14px 16px;
      overflow-x: auto;
      margin: 12px 0 18px;
    }
    pre code {
      background: transparent;
      padding: 0;
      font-size: 13px;
      line-height: 1.5;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      margin: 14px 0 20px;
      font-size: 14px;
    }
    th, td {
      text-align: left;
      padding: 10px 12px;
      border: 1px solid var(--border);
    }
    th { background: var(--surface); font-weight: 600; }
    .screenshots-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
      gap: 14px;
      margin: 18px 0 28px;
    }
    .screenshot-card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 10px;
      text-align: center;
    }
    .screenshot-card img {
      width: 100%;
      height: auto;
      border-radius: 10px;
      display: block;
      margin-bottom: 8px;
    }
    .screenshot-card span {
      font-size: 12px;
      font-weight: 600;
      color: var(--muted);
    }
  </style>
</head>
<body>
  <main>
    <header class="meta">
      <span><strong>Auric</strong> · Native iOS SwiftUI Repository (<code>com.paidguy.auric</code>)</span>
      <a href="/PROJECT_STRUCTURE.md">Raw PROJECT_STRUCTURE.md</a>
    </header>
    <section class="screenshots-grid" aria-label="Native iOS Screenshots">
      <div class="screenshot-card">
        <img src="/docs/screenshots/home-library.png" alt="Auric Home & Liquid Glass Dock" loading="lazy" />
        <span>Home &amp; Liquid Glass</span>
      </div>
      <div class="screenshot-card">
        <img src="/docs/screenshots/now-playing-full-bleed.png" alt="Now Playing Full-Bleed Poster" loading="lazy" />
        <span>Full-Bleed Poster</span>
      </div>
      <div class="screenshot-card">
        <img src="/docs/screenshots/now-playing-floating.png" alt="Now Playing Floating Studio Card" loading="lazy" />
        <span>Floating Cover</span>
      </div>
      <div class="screenshot-card">
        <img src="/docs/screenshots/now-playing-lyrics.png" alt="Word-Synced Karaoke Lyrics" loading="lazy" />
        <span>Word-Synced Lyrics</span>
      </div>
      <div class="screenshot-card">
        <img src="/docs/screenshots/settings-app-interface.png" alt="App Interface Settings" loading="lazy" />
        <span>App Interface</span>
      </div>
    </section>
    ${body}
  </main>
</body>
</html>`;
}

const server = http.createServer((req, res) => {
  const urlPath = (req.url || "/").split("?")[0];

  if (urlPath === "/health") {
    res.writeHead(200, { "Content-Type": "application/json; charset=utf-8" });
    res.end(JSON.stringify({ status: "ok", target: "ios/Auric", docs: "PROJECT_STRUCTURE.md" }));
    return;
  }

  if (urlPath.startsWith("/docs/screenshots/") || urlPath.startsWith("/docs/assets/")) {
    const safeRel = path.normalize(urlPath).replace(/^(\.\.(\/|\\|$))+/, "");
    const assetPath = path.join(ROOT_DIR, safeRel);
    if (assetPath.startsWith(path.join(ROOT_DIR, "docs")) && fs.existsSync(assetPath)) {
      const ext = path.extname(assetPath).toLowerCase();
      const contentType =
        ext === ".png"
          ? "image/png"
          : ext === ".svg"
            ? "image/svg+xml"
            : "application/octet-stream";
      res.writeHead(200, { "Content-Type": contentType, "Cache-Control": "public, max-age=3600" });
      fs.createReadStream(assetPath).pipe(res);
      return;
    }
  }

  let markdown = "# Auric\n\n`PROJECT_STRUCTURE.md` not found.";
  try {
    markdown = fs.readFileSync(DOCS_PATH, "utf8");
  } catch {
    // Fallback text above
  }

  if (urlPath === "/PROJECT_STRUCTURE.md") {
    res.writeHead(200, { "Content-Type": "text/markdown; charset=utf-8" });
    res.end(markdown);
    return;
  }

  res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
  res.end(buildPage(markdown));
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`Auric native iOS project documentation server listening on http://0.0.0.0:${PORT}`);
});
