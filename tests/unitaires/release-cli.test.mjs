// La ligne de commande de outils/version.mjs, sur une copie jetable du dépôt.
import { test } from "node:test";
import assert from "node:assert/strict";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { execFileSync, spawnSync } from "node:child_process";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const script = fileURLToPath(new URL("../../outils/version.mjs", import.meta.url));

test("poser, decider, developper", (t) => {
  const d = mkdtempSync(join(tmpdir(), "version-"));
  t.after(() => rmSync(d, { recursive: true, force: true }));
  for (const f of ["r/DESCRIPTION", "package.json", "clients/claude/.claude-plugin/plugin.json", "NEWS.md"]) {
    mkdirSync(join(d, dirname(f)), { recursive: true });
    cpSync(new URL(`../../${f}`, import.meta.url), join(d, f));
  }
  execFileSync("git", ["init", "-q"], { cwd: d });
  const cli = (...a) => spawnSync(process.execPath, [script, ...a], { encoding: "utf8", env: { ...process.env, VERSION_RACINE: d } });
  const npm = () => JSON.parse(readFileSync(join(d, "package.json"), "utf8")).version;

  assert.equal(cli("developper").status, 0);
  assert.equal(cli("poser", "2099.01.1").status, 1, "mois avec zéro refusé");
  assert.equal(cli("poser", "2099.1.1").status, 0);
  assert.equal(npm(), "2099.1.1");
  assert.equal(cli().stdout, "2099.1.1\n");
  assert.equal(cli("verifier").status, 0);
  assert.match(cli("notes").stdout, /\S/);
  assert.equal(cli("decider", "abc", "", "non").stdout, "publier\n");
  assert.equal(cli("decider", "abc", "abc", "oui").stdout, "rien\n");
  assert.equal(cli("developper").status, 0);
  assert.equal(npm(), "2099.1.1-9000");
  assert.match(cli("suivante", "2099.01").stdout, /^2099\.1\./);
  assert.equal(cli("suivante", "x").status, 1);
  assert.equal(cli("monter").status, 1, "commande retirée");
});
