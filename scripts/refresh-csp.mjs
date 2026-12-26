// Run from the project root after reviewing changes to the two inline scripts.
// No dependencies, network calls or changes to other parts of the HTML.
import {createHash} from "node:crypto";
import {readFileSync, writeFileSync} from "node:fs";
const path = new URL("../index.html", import.meta.url);
const html = readFileSync(path,"utf8");
const blocks = [...html.matchAll(/<script>([\s\S]*?)<\/script>/gi)];
if(blocks.length !== 2 || html.match(/<script\b/gi)?.length !== 2)
  throw Error("Expected only the launch check and game. Review new scripts separately.");
const hashes = blocks.map(([,source])=>{
  const bytes = source.replace(/\r\n?/g,"\n");
  return "'sha256-"+createHash("sha256").update(bytes,"utf8").digest("base64")+"'";
}).join(" ");
const marker = /(<meta http-equiv="Content-Security-Policy" content="[^"]*?script-src )('sha256-[A-Za-z0-9+/=]+' ){2}(?=https:\/\/cdn\.jsdelivr\.net\/npm\/)/;
if(!marker.test(html))throw Error("Unexpected policy. Review the allowed sources.");
const updated=html.replace(marker,(_,prefix)=>prefix+hashes+" ");
if (html===updated) console.log("The policy matches both scripts.");
else if(process.argv.includes("--check"))throw Error("Stale policy. Run node scripts/refresh-csp.mjs");
else {
  writeFileSync(path,updated);
  console.log("Updated both script hashes in index.html.");
}
