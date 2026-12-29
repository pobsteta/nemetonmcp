// Versions, règle de nemeton. Source de vérité : r/DESCRIPTION, recopiée dans
// package.json et clients/claude/.claude-plugin/plugin.json ; NEWS.md est le
// journal des versions.
//
// Publiée : AAAA.M.N (mois sans zéro, N repart à 1 chaque mois). Entre deux
// versions : AAAA.M.N.9000, N étant la dernière publiée ; npm et le manifeste
// de plugin refusent quatre nombres : ils portent AAAA.M.N-9000.
//
// Usage :
//   node outils/version.mjs                    affiche la version
//   node outils/version.mjs verifier           échoue si fichiers ou journal divergent
//   node outils/version.mjs suivante [AAAA.MM] prochaine version (défaut : mois UTC)
//   node outils/version.mjs poser [AAAA.M.N]   pose la version stable et son
//                                              entrée en tête de NEWS.md
//   node outils/version.mjs developper         revient en .9000
//   node outils/version.mjs notes [AAAA.M.N]   section de NEWS.md d'une version
//   node outils/version.mjs decider SHA TAG_SHA RELEASE(oui|non)
//                                              que doit faire release.yml ?
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

// VERSION_RACINE : les tests font travailler ce script sur une copie du dépôt.
const racine = process.env.VERSION_RACINE || join(dirname(fileURLToPath(import.meta.url)), "..");
const chemin = (f) => join(racine, f);
const lire = (f) => readFileSync(chemin(f), "utf8");
const FICHIERS = { description: "r/DESCRIPTION", npm: "package.json", plugin: "clients/claude/.claude-plugin/plugin.json", news: "NEWS.md" };
const STABLE = /^[1-9]\d{3}\.([1-9]|1[0-2])\.[1-9]\d*$/;

function echec(message) {
  console.error(`Erreur : ${message}`);
  process.exit(1);
}

// { base, dev } ; null si la forme n'est ni AAAA.M.N ni AAAA.M.N.9000.
export function lireVersion(v) {
  const dev = String(v).endsWith(".9000");
  const base = dev ? v.slice(0, -5) : String(v);
  return STABLE.test(base) ? { base, dev } : null;
}

// Liste des défauts ; vide si tout concorde.
export function incoherences({ description, npm, plugin, titre }) {
  const v = lireVersion(description);
  if (!v) return [`r/DESCRIPTION : '${description}' n'est ni AAAA.M.N ni AAAA.M.N.9000`];
  const attendue = v.dev ? `${v.base}-9000` : v.base;
  const defauts = [];
  if (npm !== attendue) defauts.push(`package.json : ${npm}, attendu ${attendue}`);
  if (plugin !== attendue) defauts.push(`plugin.json : ${plugin}, attendu ${attendue}`);
  if (!v.dev && titre !== `# nemetonmcp ${v.base}` && !titre?.startsWith(`# nemetonmcp ${v.base} `)) {
    defauts.push(`journal des versions : entrée de tête '${titre}', attendu ${v.base}`);
  }
  return defauts;
}

// Message si v n'est pas la suite des étiquettes : dernier N de son mois + 1
// (1 pour un nouveau mois), et jamais un mois antérieur au dernier publié.
export function horsSuite(v, etiquettes) {
  const rang = (x) => x.split(".")[0] * 12 + Number(x.split(".")[1]);
  const mois = v.split(".").slice(0, 2).join(".");
  const anterieur = etiquettes.map((e) => e.replace(/^v/, ""))
    .some((e) => /^\d{4}\.\d{1,2}\.\d+$/.test(e) && rang(e) > rang(v));
  if (anterieur) return `${v} n'est pas la suite : un mois plus récent est déjà publié`;
  const attendue = suivante("", etiquettes, mois);
  return v === attendue ? null : `${v} n'est pas la suite : attendu ${attendue}`;
}

export function dateParis(date = new Date()) {
  return date.toLocaleDateString("en-CA", { timeZone: "Europe/Paris" });
}

// tag : commit pointé par vX (null s'il n'existe pas) ; release : existe-t-elle ?
export function decider({ fichiers, sha, tag, release, etiquettes = [] }) {
  const defauts = incoherences(fichiers);
  if (defauts.length) return { action: "erreur", message: defauts.join(" ; ") };
  const { base, dev } = lireVersion(fichiers.description);
  if (dev) return { action: "rien", message: `${fichiers.description} : version de travail, rien à publier.` };
  if (!tag) {
    const defaut = horsSuite(base, etiquettes);
    if (defaut) return { action: "erreur", message: defaut };
    return { action: "publier", message: `v${base} : étiquette et release à créer.` };
  }
  if (release) return { action: "rien", message: `v${base} est déjà publiée.` };
  if (tag === sha) return { action: "release", message: `v${base} : étiquette posée, release à créer.` };
  return { action: "avertir", message: `v${base} étiquetée sur un autre commit (${tag}) et sans release : à corriger à la main.` };
}

// Journal d'une version stable : la section « (en cours) » de tête est datée ;
// sans elle, une section est ajoutée avec les lignes données.
export function poser(actuelle, v, journal, lignes, date) {
  const titre = `# nemetonmcp ${v} (${date})`;
  if (journal.startsWith("# nemetonmcp (en cours)\n")) return journal.replace("# nemetonmcp (en cours)", titre);
  const corps = lignes.length ? lignes.map((l) => `- ${l}`).join("\n") : "- Maintenance.";
  return `${titre}\n\n${corps}\n\n${journal}`.trimEnd() + "\n";
}

export function developper(v) {
  const lue = lireVersion(v);
  if (!lue) throw new Error(`version non conforme : ${v}`);
  return `${lue.base}.9000`;
}

function versions() {
  const description = lire(FICHIERS.description).match(/^Version:\s*(\S+)/m)?.[1];
  const npm = JSON.parse(lire(FICHIERS.npm)).version;
  const plugin = JSON.parse(lire(FICHIERS.plugin)).version;
  const titre = journal().match(/^# .*$/m)?.[0].trimEnd();
  return { description, npm, plugin, titre };
}

function journal() {
  return existsSync(chemin(FICHIERS.news)) ? lire(FICHIERS.news) : "";
}

// Mois courant « AAAA.M », en UTC, sans zéro initial.
export function moisCourant(date = new Date()) {
  return `${date.getUTCFullYear()}.${date.getUTCMonth() + 1}`;
}

// « AAAA.MM » ou « AAAA.M » → « AAAA.M » ; undefined si invalide.
export function normaliserMois(mois) {
  const m = /^(\d{4})\.(\d{1,2})$/.exec(mois ?? "");
  if (!m || +m[2] < 1 || +m[2] > 12) return undefined;
  return `${+m[1]}.${+m[2]}`;
}

// Prochaine version du mois : le plus grand N parmi les étiquettes vAAAA.M.N
// (ou vAAAA.MM.N) du mois et la version courante, plus 1. Les autres mois, les
// anciennes versions 0.* et les étiquettes non numériques n'influent pas.
export function suivante(actuelle, etiquettes, mois = moisCourant()) {
  const cible = normaliserMois(mois);
  if (!cible) throw new Error(`mois invalide : '${mois}' (attendu AAAA.MM)`);
  const numeros = [...etiquettes.map((e) => e.replace(/^v/, "")), actuelle ?? ""]
    .map((x) => /^(\d{4})\.(\d{1,2})\.(\d+)$/.exec(x))
    .filter((m) => m && normaliserMois(`${m[1]}.${m[2]}`) === cible)
    .map((m) => Number(m[3]));
  return `${cible}.${Math.max(0, ...numeros) + 1}`;
}

function git(...args) {
  try { return execFileSync("git", args, { cwd: racine, encoding: "utf8" }).trim(); } catch { return ""; }
}

function etiquettes() {
  return git("tag", "--list", "v[0-9]*").split("\n").filter(Boolean);
}

// Sujets des commits depuis la dernière étiquette, hors commits de version.
function nouveautes() {
  const derniere = git("describe", "--tags", "--abbrev=0", "--match", "v[0-9]*");
  const plage = derniere ? `${derniere}..HEAD` : "HEAD";
  return git("log", plage, "--no-merges", "--format=%s")
    .split("\n").map((s) => s.trim())
    .filter((s) => s && !/^Version \d+\.\d+\.\d+/.test(s));
}

function ecrireVersion(v) {
  const desc = lire(FICHIERS.description).replace(/^Version:\s*\S+/m, `Version: ${v}`);
  writeFileSync(chemin(FICHIERS.description), desc);
  const json = v.replace(/\.9000$/, "-9000");
  // Remplacement ciblé plutôt que JSON.stringify : la mise en forme reste.
  for (const f of [FICHIERS.npm, FICHIERS.plugin]) {
    const texte = lire(f).replace(/^(\s*"version":\s*")[^"]*(")/m, `$1${json}$2`);
    if (JSON.parse(texte).version !== json) echec(`version introuvable dans ${f}`);
    writeFileSync(chemin(f), texte);
  }
}

export function notes(texte, v) {
  const lignes = texte.split("\n");
  const debut = lignes.findIndex((l) => l.startsWith(`# nemetonmcp ${v} `) || l === `# nemetonmcp ${v}`);
  if (debut < 0) return "";
  const fin = lignes.findIndex((l, i) => i > debut && l.startsWith("# nemetonmcp "));
  return lignes.slice(debut + 1, fin < 0 ? undefined : fin).join("\n").trim();
}

const [commande, arg, ...reste] = process.argv.slice(2);
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const v = versions();
  switch (commande) {
    case undefined:
      console.log(v.description);
      break;
    case "verifier": {
      const defauts = incoherences(v);
      if (defauts.length) echec(defauts.join(" ; "));
      console.log(`Versions alignées : ${v.description}`);
      break;
    }
    case "suivante":
      try { console.log(suivante(v.description, etiquettes(), arg)); } catch (e) { echec(e.message); }
      break;
    case "poser": {
      if (arg && !STABLE.test(arg)) echec(`version non conforme AAAA.M.N : ${arg}`);
      const n = arg ?? suivante("", etiquettes());
      if (etiquettes().includes(`v${n}`)) echec(`v${n} existe déjà`);
      const defaut = horsSuite(n, etiquettes());
      if (defaut) echec(defaut);
      ecrireVersion(n);
      writeFileSync(chemin(FICHIERS.news), poser(v.description, n, journal(), nouveautes(), dateParis()));
      console.log(n);
      break;
    }
    case "developper":
      try { ecrireVersion(developper(v.description)); } catch (e) { echec(e.message); }
      console.log(developper(v.description));
      break;
    case "notes":
      console.log(notes(journal(), arg ?? v.description));
      break;
    case "decider": {
      const [tag, release] = reste;
      const d = decider({ fichiers: v, sha: arg, tag: tag || null, release: release === "oui", etiquettes: etiquettes() });
      if (d.action === "erreur") echec(d.message);
      console.error(d.message);
      console.log(d.action);
      break;
    }
    default:
      echec(`commande inconnue : ${commande} (verifier, suivante, poser, developper, notes, decider)`);
  }
}
