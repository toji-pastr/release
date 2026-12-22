import fs from "node:fs/promises";
import path from "node:path";

/**
 * Checks the build's installers and gives the VS Code companion its fixed name.
 *
 * The installers keep the names the source's electron-builder config gave
 * them: the self-update feeds (latest*.yml) and the manifest both carry those
 * names, so nothing downstream has to know them in advance. A build with a
 * missing or an extra installer fails here, before anything is uploaded.
 */
const INSTALLERS = [
  { label: "Windows installer", match: /setup\.exe$/i },
  { label: "Apple Silicon dmg", match: /arm64\.dmg$/i },
  { label: "Intel dmg", match: /x64\.dmg$/i },
];

const [releaseDir] = process.argv.slice(2);

if (!releaseDir) {
  console.error("Usage: node scripts/alias-release.mjs <releaseDir>");
  process.exit(1);
}

async function main() {
  const absoluteReleaseDir = path.resolve(releaseDir);
  const entries = await fs.readdir(absoluteReleaseDir);

  for (const { label, match } of INSTALLERS) {
    const found = entries.filter((entry) => match.test(entry));
    if (found.length !== 1) {
      throw new Error(`Expected one ${label}, found ${found.length}: ${found.join(", ") || "none"}`);
    }
    console.log(`${label}: ${found[0]}`);
  }

  // The VS Code companion rides along: the site serves it under one name.
  for (const entry of entries) {
    if (/^snippets-plus-.*\.zip$/.test(entry)) {
      await fs.copyFile(
        path.join(absoluteReleaseDir, entry),
        path.join(absoluteReleaseDir, "snippets-plus-installer.zip"),
      );
    }
  }

  // Anything else that is an installer by extension is not ours to publish.
  for (const entry of entries) {
    const isInstaller = entry.endsWith(".dmg") || entry.endsWith(".exe");
    if (isInstaller && !INSTALLERS.some(({ match }) => match.test(entry))) {
      await fs.rm(path.join(absoluteReleaseDir, entry));
    }
  }
}

main().catch((error) => {
  console.error("Failed to check release installers:", error);
  process.exit(1);
});
