// Fonds de carte (mission 405) : adresses, attributions, signal de victor,
// repli et transparence. Sans navigateur ni réseau.
import { test } from "node:test";
import assert from "node:assert/strict";

let meta = null;
const stockage = new Map();
globalThis.window = globalThis;
globalThis.document = {
  documentElement: { lang: "fr" },
  querySelectorAll: () => [],
  querySelector: (s) => (s.includes("nemeton-fonds-externes") ? meta : null)
};
globalThis.localStorage = {
  getItem: (k) => (stockage.has(k) ? stockage.get(k) : null),
  setItem: (k, v) => stockage.set(k, String(v)),
  removeItem: (k) => stockage.delete(k)
};
await import("../../clients/claude/vues/moteur/nemeton-view.js");
const NV = globalThis.NV;
const fond = (id) => NV.FONDS.find((f) => f.id === id);

test("cinq fonds rangés par famille, le simple d'abord et sans adresse", () => {
  assert.deepEqual(NV.FONDS.map((f) => [f.id, f.famille || null]),
    [["simple", null], ["osm", "OpenStreetMap"], ["topo", "OpenStreetMap"], ["photo", "IGN"], ["plan", "IGN"]]);
  assert.equal(fond("simple").url, undefined);
});

test("adresses et zooms des fonds", () => {
  assert.equal(fond("osm").url, "https://tile.openstreetmap.org/{z}/{x}/{y}.png");
  assert.equal(fond("osm").zoomMax, 19);
  assert.equal(fond("topo").url, "https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png");
  assert.equal(fond("topo").zoomMax, 17);
  for (const [id, couche, format] of [["photo", "ORTHOIMAGERY.ORTHOPHOTOS", "image/jpeg"],
    ["plan", "GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2", "image/png"]]) {
    const u = new URL(fond(id).url);
    assert.equal(u.origin + u.pathname, "https://data.geopf.fr/wmts");
    for (const [k, v] of Object.entries({ LAYER: couche, FORMAT: format, STYLE: "normal", TILEMATRIXSET: "PM" }))
      assert.equal(u.searchParams.get(k), v);
    assert.equal(fond(id).zoomMax, 19);
  }
});

test("attributions complètes, avec leurs liens", () => {
  NV.lang = "fr";
  assert.match(NV.attributionFond(fond("osm")), /href="https:\/\/www\.openstreetmap\.org\/copyright".*OpenStreetMap contributors/);
  const topo = NV.attributionFond(fond("topo"));
  for (const m of [/openstreetmap\.org\/copyright/, /SRTM/, /opentopomap\.org/, /CC-BY-SA/]) assert.match(topo, m);
  for (const id of ["photo", "plan"]) assert.match(NV.attributionFond(fond(id)), /IGN.*Licence Ouverte 2\.0/);
});

test("sans le signal de victor (claude.ai), aucun fond externe", () => {
  meta = null;
  assert.equal(NV.fondsPermis(), false);
  meta = { getAttribute: () => "non" };
  assert.equal(NV.fondsPermis(), false);
  meta = { getAttribute: () => "oui" };
  assert.equal(NV.fondsPermis(), true);
});

test("le choix est gardé ; inconnu ou stockage refusé : simple", () => {
  stockage.set("nemeton-fond", '"photo"');
  assert.equal(NV.fondChoisi().id, "photo");
  stockage.set("nemeton-fond", '"google"');
  assert.equal(NV.fondChoisi().id, "simple");
  const ls = globalThis.localStorage;
  globalThis.localStorage = { getItem() { throw new Error("refusé"); } };
  assert.equal(NV.fondChoisi().id, "simple");
  globalThis.localStorage = ls;
});

test("repli après trois images en échec de suite ; une image reçue remet à zéro", () => {
  let replis = 0;
  const s = NV.suiviTuiles(() => replis++);
  s.echec(); s.echec(); s.recue(); s.echec(); s.echec();
  assert.equal(replis, 0);
  s.echec(); s.echec();
  assert.equal(replis, 1);
});

test("transparence : remplissage atténué, hachures lisibles, fond simple inchangé", () => {
  assert.equal(NV.remplissage(0.8, "#123456", 1), 0.8);
  assert.equal(NV.remplissage(0.8, "#123456", 0.5), 0.4);
  assert.equal(NV.remplissage(1, "url(#nv-hachures)", 0.1), 0.7);
  assert.equal(NV.remplissage(0, "transparent", 0.5), 0);
});
