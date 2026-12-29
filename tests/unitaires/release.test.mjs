// Décision de publication et forme des versions (règle de nemeton).
import { test } from "node:test";
import assert from "node:assert/strict";
import { lireVersion, incoherences, decider, poser, developper } from "../../outils/version.mjs";

const stable = { description: "2026.12.6", npm: "2026.12.6", plugin: "2026.12.6", titre: "# nemetonmcp 2026.12.6 (2026-12-30)" };
const dev = { description: "2026.12.5.9000", npm: "2026.12.5-9000", plugin: "2026.12.5-9000", titre: "# nemetonmcp (en cours)" };

test("formes acceptées : AAAA.M.N et AAAA.M.N.9000 seulement", () => {
  assert.deepEqual(lireVersion("2026.12.6"), { base: "2026.12.6", dev: false });
  assert.deepEqual(lireVersion("2026.12.5.9000"), { base: "2026.12.5", dev: true });
  for (const v of ["2026.12.5.9001", "2026.09.1", "2026.13.1", "2026.12.0", "2026.12.5-9000", "0.9.3", ""]) {
    assert.equal(lireVersion(v), null, v);
  }
});

test("cohérence des fichiers et du journal", () => {
  assert.deepEqual(incoherences(stable), []);
  assert.deepEqual(incoherences(dev), []);
  assert.match(incoherences({ ...stable, titre: "# nemetonmcp 2026.12.5 (2026-12-29)" })[0], /journal/);
  assert.match(incoherences({ ...stable, titre: "# nemetonmcp (en cours)" })[0], /journal/);
  assert.match(incoherences({ ...stable, titre: "# nemetonmcp 2026.12.60" })[0], /journal/);
  assert.match(incoherences({ ...dev, npm: "2026.12.5" })[0], /package\.json/);
  assert.match(incoherences({ ...dev, plugin: "2026.12.5.9000" })[0], /plugin\.json/);
  assert.match(incoherences({ ...dev, description: "2026.12.5.9001" })[0], /DESCRIPTION/);
});

test("decider", () => {
  const d = (e) => decider({ fichiers: stable, sha: "aaa", tag: null, release: false, ...e }).action;
  assert.equal(d({ fichiers: dev }), "rien");
  assert.equal(d({}), "publier");
  assert.equal(d({ tag: "aaa" }), "release", "tag posé, release manquante : la relance la crée");
  assert.equal(d({ tag: "aaa", release: true }), "rien");
  assert.equal(d({ tag: "bbb", release: true }), "rien");
  assert.equal(d({ tag: "bbb" }), "avertir", "tag ailleurs et pas de release");
  assert.equal(d({ fichiers: { ...stable, titre: "# nemetonmcp 2026.12.5" } }), "erreur", "journal en retard");
  assert.equal(d({ fichiers: { ...stable, description: "2026.09.1" } }), "erreur");
});

test("poser puis developper", () => {
  const journal = "# nemetonmcp (en cours)\n\n- A.\n\n# nemetonmcp 2026.12.5 (2026-12-29)\n";
  const p = poser("2026.12.5.9000", "2026.12.6", journal, [], "2026-12-30");
  assert.equal(p, "# nemetonmcp 2026.12.6 (2026-12-30)\n\n- A.\n\n# nemetonmcp 2026.12.5 (2026-12-29)\n");
  const q = poser("2026.12.5.9000", "2026.12.6", "# nemetonmcp 2026.12.5 (x)\n", ["B."], "2026-12-30");
  assert.equal(q, "# nemetonmcp 2026.12.6 (2026-12-30)\n\n- B.\n\n# nemetonmcp 2026.12.5 (x)\n");
  assert.equal(developper("2026.12.6"), "2026.12.6.9000");
  assert.equal(developper("2026.12.6.9000"), "2026.12.6.9000");
});
