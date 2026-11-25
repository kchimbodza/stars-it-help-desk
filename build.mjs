// Builds public/index.html: one self-contained page (React + app + styles inlined).
// Run: node build.mjs   (or npm run build)
import { build } from "esbuild";
import fs from "fs";
// Step 1: esbuild joins src/main.jsx and every file it imports into one small JavaScript file (kept in memory).
const out = await build({ entryPoints: ["src/main.jsx"], bundle: true, minify: true, write: false, format: "iife",
  jsx: "automatic", define: { "process.env.NODE_ENV": '"production"' }, target: "es2019", legalComments: "none" });
// A "</script" inside the code would end the <script> tag too early, so write it as "<\/script".
const js = out.outputFiles[0].text.replace(/<\/script/gi, "<\\/script");
// Step 2: put the styles and the code inside one HTML page.
const css = fs.readFileSync("src/styles.css", "utf8");
const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>STARS help desk</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<style>${css}</style>
</head>
<body>
<div id="root"></div>
<script>${js}</script>
</body>
</html>`;
// Step 3: save the page. server.js serves it, and it also works on its own as the online link.
fs.mkdirSync("public", { recursive: true });
fs.writeFileSync("public/index.html", html);
console.log("public/index.html written, " + Math.round(html.length / 1024) + " KB");
