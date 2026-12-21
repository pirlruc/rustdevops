// Stands in for the Tauri CLI, so that a call of tauri-build tests the workflow and
// not an application. It checks its arguments and writes one file for each bundle,
// and a signature when it has the key.
const fs = require("node:fs");
const { execFileSync } = require("node:child_process");

const [command, flag, bundles, ...rest] = process.argv.slice(2);
if (command !== "build" || flag !== "--bundles" || rest.join(" ") !== "-- --locked") {
  throw new Error(`unexpected arguments: ${process.argv.slice(2).join(" ")}`);
}
console.log(execFileSync("cargo", ["--version"], { encoding: "utf8" }).trim());
console.log(`signing key: ${process.env.TAURI_SIGNING_PRIVATE_KEY ? "present" : "absent"}`);
for (const type of bundles.split(",")) {
  const folder = `src-tauri/target/release/bundle/${type}`;
  fs.mkdirSync(folder, { recursive: true });
  fs.writeFileSync(`${folder}/app.${type}`, "stand-in\n");
  // The real CLI signs only with the key and the updater on.
  if (process.env.TAURI_SIGNING_PRIVATE_KEY) fs.writeFileSync(`${folder}/app.${type}.sig`, "stand-in\n");
}
