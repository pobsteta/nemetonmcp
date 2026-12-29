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

/* Le sélecteur avec un Leaflet et un DOM factices (le vrai navigateur est
 * dans tests/vues.test.mjs, que la mesure de couverture ne voit pas). */
function element(extra = {}) {
  const ecouteurs = {};
  return Object.assign({
    value: "", hidden: false, textContent: "", attributs: {},
    addEventListener: (t, f) => { ecouteurs[t] = f; },
    declencher: (t) => ecouteurs[t](),
    setAttribute(k, v) { this.attributs[k] = v; }
  }, extra);
}
function monter({ enLigne = true } = {}) {
  const liste = element(), curseur = element(), message = element(), bloc = element();
  const boite = element({ querySelector: (s) => ({ select: liste, input: curseur, p: message, ".nv-fond__remplissage": bloc })[s] });
  const tuiles = [];
  const chemin = element();
  const couches = [];
  const rendu = { _updateStyle(c) { c._path.setAttribute("fill-opacity", c.options.fillOpacity); } };
  globalThis.L = {
    svg: () => rendu,
    map: (el, o) => ({
      attributionControl: { setPrefix() {} },
      createPane: () => ({ style: {} }),
      getContainer: () => ({ classList: { toggle() {} } }),
      eachLayer: (f) => couches.forEach(f),
      options: o
    }),
    control: () => ({ addTo() { this.onAdd(); } }),
    DomUtil: { create: () => boite },
    DomEvent: { disableClickPropagation() {}, disableScrollPropagation() {} },
    tileLayer: (url, options) => {
      const t = { url, options, ecouteurs: {}, retiree: false,
        on(n, f) { this.ecouteurs[n] = f; return this; }, addTo() { tuiles.push(this); }, remove() { this.retiree = true; } };
      return t;
    }
  };
  Object.defineProperty(globalThis, "navigator", { value: { onLine: enLigne }, configurable: true });
  meta = { getAttribute: () => "oui" };
  NV.carte("carte");
  const parcelle = { _renderer: rendu, _path: chemin, options: { fill: true, fillOpacity: 0.8, color: "#000" } };
  couches.push(parcelle);
  const choisir = (id) => { liste.value = id; liste.declencher("change"); };
  return { liste, curseur, message, bloc, tuiles, chemin, choisir };
}

test("sélecteur : choix, tuiles, curseur, retour au simple", () => {
  stockage.clear();
  const s = monter();
  assert.equal(s.tuiles.length, 0);
  assert.equal(s.bloc.hidden, true);
  s.choisir("topo");
  assert.equal(s.tuiles[0].options.maxNativeZoom, 17);
  assert.equal(s.tuiles[0].options.keepBuffer, 0);
  assert.equal(s.tuiles[0].options.referrerPolicy, "strict-origin-when-cross-origin");
  assert.equal(s.chemin.attributs["fill-opacity"], 0.48);
  s.curseur.value = "0.25"; s.curseur.declencher("input");
  assert.equal(s.chemin.attributs["fill-opacity"], 0.2);
  assert.equal(stockage.get("nemeton-remplissage"), "0.25");
  s.choisir("simple");
  assert.equal(s.tuiles[0].retiree, true);
  assert.equal(s.chemin.attributs["fill-opacity"], 0.8);
});

test("sélecteur : repli hors ligne ou sur échecs, sans effacer le choix", () => {
  stockage.set("nemeton-fond", '"plan"');
  const hors = monter({ enLigne: false });
  assert.equal(hors.tuiles.length, 0);
  assert.equal(hors.liste.value, "simple");
  assert.equal(hors.message.textContent, NV.t("fond_repli"));
  const s = monter();
  for (let i = 0; i < 3; i++) s.tuiles[0].ecouteurs.tileerror();
  assert.equal(s.liste.value, "simple");
  assert.equal(stockage.get("nemeton-fond"), '"plan"');
});
