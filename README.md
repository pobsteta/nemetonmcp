# nemetonmcp

<!-- badges: start -->
[![CI](https://github.com/pobsteta/nemetonmcp/actions/workflows/ci.yml/badge.svg)](https://github.com/pobsteta/nemetonmcp/actions/workflows/ci.yml)
[![Version](https://img.shields.io/github/v/release/pobsteta/nemetonmcp?sort=semver&logo=github&label=version&color=blue)](https://github.com/pobsteta/nemetonmcp/releases/latest)
[![codecov](https://codecov.io/gh/pobsteta/nemetonmcp/graph/badge.svg)](https://codecov.io/gh/pobsteta/nemetonmcp)
[![License: EUPL-1.2](https://img.shields.io/badge/License-EUPL--1.2-blue.svg)](https://eupl.eu/1.2/fr/) [![Méthode](https://img.shields.io/badge/m%C3%A9thode-Imp%C3%A9ratrice-8d6e63)](https://pobsteta.github.io/methode-imperatrice/)
<!-- badges: end -->

Visualisation de [nemeton](https://github.com/pobsteta/nemeton) dans Claude,
sous forme de plugin : un **connecteur MCP** qui calcule, et des
**artéfacts Claude** (pages web publiées, partageables par lien) qui affichent.
L'application [nemetonshiny](https://github.com/pobsteta/nemetonshiny) reste la
référence fonctionnelle.

Le brief qui cadre le projet est dans
[`specs/BRIEF-visualisation-nemeton-claude.md`](specs/BRIEF-visualisation-nemeton-claude.md).

## Contenu (lots 1 à 3)

| Dossier | Rôle |
| --- | --- |
| `r/` | Paquet R **nemetonmcp** : étend le serveur MCP de nemetonshiny (10 outils existants, dont `croiser_onf` et `appliquer_ugf` pour les UGF numérotées depuis le parcellaire ONF) avec `chercher_commune`, `parcelles_commune`, `creer_projet`, `vue_atlas`, `contexte_carto`, `detail_indicateur`, `fiche_projet` (fiche d'un projet en cache, avec un bloc `display_report` pour VICTOR), les outils du plan d'actions (`plan_actions`, `ajouter_action`, `modifier_action`, `supprimer_action`, `profils_experts`, `exporter_marculus`) `vue_rasters` (rasters du projet pré-rendus en PNG géoréférencés : santé des forêts, accessibilité, climat de la régénération) `alertes_sanitaires` (alertes de dépérissement par UGF, tirées des mêmes couches, pour la conversation) `regen_essences` (essences les mieux adaptées à la régénération par UGF, classement du cœur sur l'analyse de régénération en cache) et `chercher_connaissances` (passages du corpus documentaire RAG avec leurs citations ; base `NEMETON_KNOWLEDGE_DB_URL` ou `NEMETON_DB_URL`, embedding `NEMETON_MCP_RAG_EMBED` et sa clé) ; le sert en local (stdio) ou à distance (HTTP, authentification Keycloak, liens de téléchargement signés) |
| `clients/claude/` | **Plugin Claude Code** : manifeste (`.claude-plugin/plugin.json`), déclaration du serveur MCP `nemeton` (`.mcp.json`), vues et skill ci-dessous |
| `clients/claude/vues/moteur/` | Moteur commun des vues : `nemeton-view.js` (carte Leaflet, fond vectoriel ou fonds en tuiles sur le PC, palettes, radar, i18n FR/EN, appels au connecteur) et `nemeton-view.css` (charte, thème clair et sombre, styles Leaflet inlinés) |
| `clients/claude/vues/selection/` | **Vue 0 — Sélection des parcelles** : carte de la commune, clic pour ajouter ou retirer, recherche « AB 12 », sélection au rectangle, surface totale, BD Forêt en repère, « Créer le projet » via le connecteur ou liste d'IDU à copier |
| `clients/claude/vues/atlas/` | **Vue 1 — Atlas du projet** : rail des 12 familles, carte choroplèthe ou bivariée 5 × 5, tableau lié à la carte, fiche d'UG avec radar 12 axes et sous-indicateurs, valeurs manquantes hachurées avec leur raison, comparaison de deux UG, « Demander à Claude », exports CSV et GeoPackage |
| `clients/claude/vues/calcul/` | **Vue 2 — Calcul en cours** : suivi en direct d'`etat_calcul` (avancement, indicateurs, temps écoulé, tâche), Annuler avec confirmation, Relancer, journal en cas d'échec, invitation à ouvrir l'Atlas ; lisible sur téléphone |
| `clients/claude/vues/plan/` | **Vue 3 — Plan d'actions partagé** : le plan du projet nemeton (le même que dans nemetonshiny), carte des UG colorée par prochaine action, type, priorité ou statut ; calendrier en vue simple, tableau, kanban, quantités et historique en vue experte ; fiche d'action modifiable selon les rôles, avec détection des modifications concurrentes ; propositions de Claude en ambre, à valider ; commentaires ancrés ; paquet Marculus |
| `clients/claude/vues/rasters/` | **Vue 4 — Cartes du projet** (santé des forêts, accessibilité, régénération) : rasters pré-rendus de FORDEAD, FAST, RECONFORT, de l'accessibilité au débardage et du climat bivarié, posés sur les UG ; frise temporelle de FORDEAD avec lecture, série de la surface touchée par UG ; unités classées par part touchée ou valeur moyenne ; valeurs de régénération par UG ; opacité réglée une fois ; « Demander à Claude » |
| `clients/claude/vues/exemples/` | Données **fictives** pour essayer les vues sans nemeton, et catalogue des familles du cœur |
| `clients/claude/skills/nemeton-vues/` | Skill du plugin : quand ouvrir quelle vue, comment la publier, contrat de données, charte |
| `.claude-plugin/marketplace.json` | Marketplace Claude Code du dépôt, qui pointe vers `clients/claude/` |
| `deploiement/` | Connecteur distant : client Keycloak, proxy HTTPS (Caddy), service systemd, variables d'environnement |
| `outils/`, `tests/` | Fabrication (CSS, données d'exemple, assemblage d'une vue, versions) et tests unitaires et de bout en bout |

## Fonds de carte sur le PC

La page qui sert les vues sur le PC (victor) pose
`<meta name="nemeton-fonds-externes" content="oui">`. Le moteur propose alors
Simple (par défaut, sans réseau), OpenStreetMap Standard (zoom 19),
OpenTopoMap (zoom 17, étiré au-delà), Photo aérienne et Plan IGN
(Géoplateforme, sans clé, zoom 19, Licence Ouverte 2.0), avec un curseur de
remplissage. Le choix est gardé dans le navigateur ; si les images ne viennent
pas, retour au fond simple. Seule l'origine de la page part en `Referer`.
Sans cette balise (claude.ai), aucune tuile n'est demandée.

Les serveurs d'OpenStreetMap et d'OpenTopoMap ne sont pas prévus pour une
application diffusée à grande échelle : à remplacer par le Plan IGN à la vente.

## Installation

### Connecteur R

Le serveur MCP tourne en local (stdio), sur la machine qui a vos projets
nemeton.

```r
# install.packages("remotes")
remotes::install_github("pobsteta/nemetonshiny@*release")  # >= 2026.11.1
remotes::install_github("pobsteta/nemetonmcp", subdir = "r")
install.packages(c("mcptools", "happign"))  # happign : repli cadastre, BD Forêt, BD TOPO
```

Le serveur se lance par `Rscript -e "nemetonmcp::serveur_mcp()"` (déjà
déclaré dans `clients/claude/.mcp.json`). Variables utiles : `NEMETON_PROJECT_DIR` (dossier
des projets, comme nemetonshiny) et `NEMETON_MCP_VUES_DIR` (dossier des
fichiers GeoJSON écrits pour les vues, par défaut le cache utilisateur R) et
`NEMETON_MCP_JETONS_DIR` (jetons de confirmation des écritures, un fichier par
jeton ; à poser sur un dossier inscriptible, `/srv/nemeton/mcp/jetons` pour le
connecteur distant). Au démarrage, `serveur_mcp()` et `serveur_mcp_distant()`
posent `TZ=Europe/Paris` et une locale UTF-8 (`C.UTF-8`, à défaut
`en_US.UTF-8`) si celle du processus ne l'est pas.

Les outils qui modifient un projet existant (`appliquer_ugf`, `croiser_onf`,
`ajouter_action`, `modifier_action`, `supprimer_action`) fonctionnent en deux
temps. Le premier appel n'écrit rien : il rend l'erreur `confirmation_requise`
avec un aperçu et un jeton. Le second, avec les mêmes arguments et le jeton
(usage unique, 10 minutes), écrit. Les erreurs sortent en `isError` avec
`code` (sur lequel décider), `erreur` et `action` (la suite à proposer).
Les chemins de fichier passés aux outils doivent être absolus : ils font
partie de l'empreinte du jeton.

### Plugin Claude Code

Le dépôt est aussi une marketplace Claude Code. Installation durable, une
fois le connecteur R installé :

```bash
claude plugin marketplace add pobsteta/nemetonmcp
claude plugin install nemeton@nemetonmcp --scope user   # ou project, local
```

Dans Claude Code, on peut aussi taper
`/plugin install nemeton --marketplace pobsteta/nemetonmcp` (Claude Code
2.1.275 ou plus). Les mises à jour se récupèrent par
`claude plugin marketplace update nemetonmcp`, puis
`claude plugin update nemeton@nemetonmcp`.

Pour essayer le plugin sans l'installer, ou pour le développer :

```bash
claude --plugin-dir <chemin de ce dépôt>/clients/claude   # charge le plugin pour la session
```

Le plugin apporte le serveur MCP `nemeton` et le skill `nemeton-vues`.

## Connecteur distant (lot 2)

Le connecteur local ne répond qu'au propriétaire d'une vue, dans l'app Claude
de bureau. Pour qu'une vue **partagée** reste vivante (créer un projet, suivre
un calcul, lire un indicateur) pour chacun de ses lecteurs, sur le web ou le
téléphone, le même serveur se sert en HTTP comme **connecteur claude.ai**.
Chaque lecteur s'y connecte avec son compte Keycloak ; ses droits suivent ses
rôles.

```mermaid
flowchart LR
    Vue["Vue partagée<br/>(capacité mcp)"] --> Claude["claude.ai<br/>connecteur « nemeton »"]
    Claude -- "jeton d'accès" --> Caddy["Caddy (HTTPS)"]
    Caddy --> R["nemetonmcp::serveur_mcp_distant()<br/>vérifie le jeton (JWKS)"]
    Claude -. "connexion OAuth" .-> KC["Keycloak<br/>realm nemeton"]
    R -. "clés publiques" .-> KC
    R --> N["nemeton / nemetonshiny"]
```

Le serveur est une *ressource protégée* au sens de la spécification MCP :

- `GET /.well-known/oauth-protected-resource` désigne Keycloak comme serveur
  d'autorisation ;
- `POST /mcp` exige un jeton d'accès Keycloak valide (signature, émetteur,
  audience, expiration), sinon `401` avec le défi
  `WWW-Authenticate` qui lance la connexion OAuth côté claude.ai ;
- les rôles du realm décident des outils : `lecteur` lit (projets, vues,
  états de calcul, plan d'actions, profils experts), `gestionnaire` et
  `admin` écrivent aussi (créer un projet, lancer ou annuler un calcul,
  modifier le plan d'actions, rapport, GeoPackage, paquet Marculus) ; un
  compte sans rôle nemeton reçoit `403`. Le compte Keycloak signe
  l'historique du plan d'actions ;
- les fichiers écrits par les outils (GeoJSON des vues, rapport, GeoPackage)
  sont servis par des liens signés valables une heure, ajoutés aux réponses
  sous `urls`.

### Mise en place

Pas-à-pas complet sur le VPS (système, DNS, PostgreSQL et Keycloak, Caddy,
installation à versions figées, surveillance, sauvegarde) :
[`deploiement/README.md`](deploiement/README.md). En résumé :

1. **Keycloak** : dans le realm nemeton neuf
   ([`deploiement/keycloak/realm-nemeton.json`](deploiement/keycloak/realm-nemeton.json)), *Clients →
   Import client* avec
   [`deploiement/keycloak/client-nemeton-claude.json`](deploiement/keycloak/client-nemeton-claude.json)
   (client confidentiel, PKCE, retour `https://claude.ai/api/mcp/auth_callback`,
   mappeurs d'audience `nemeton-claude` et `nemeton-mcp`, voir plus bas).
   Régénérer son secret (onglet *Credentials*) et donner aux comptes le rôle `lecteur`, `gestionnaire` ou
   `admin`.
2. **Serveur** : installer le paquet R (voir plus haut), puis copier
   [`deploiement/nemetonmcp.env.exemple`](deploiement/nemetonmcp.env.exemple)
   en `/etc/nemetonmcp.env` et le remplir, installer
   [`deploiement/nemetonmcp.service`](deploiement/nemetonmcp.service)
   (systemd) et [`deploiement/Caddyfile`](deploiement/Caddyfile) (HTTPS
   automatique). Le serveur R n'écoute qu'en local.
3. **Vérifier** :
   ```bash
   curl https://mcp.<domaine>/sante
   curl https://mcp.<domaine>/.well-known/oauth-protected-resource
   curl -i -X POST https://mcp.<domaine>/mcp   # 401 + WWW-Authenticate
   ```
4. **claude.ai** : *Réglages → Connecteurs → Ajouter un connecteur
   personnalisé*, nom `nemeton`, URL `https://mcp.<domaine>/mcp` ; dans
   les réglages avancés, l'identifiant `nemeton-claude` et le secret du
   client. Chaque utilisateur se connecte ensuite avec son compte Keycloak.

`NEMETON_MCP_ISOLATION=utilisateur` donne à chaque compte son propre
dossier de projets ; par défaut (`collectif`), tous les comptes de l'instance
partagent les projets, comme dans nemetonshiny.

### Audience des jetons

`NEMETON_MCP_AUDIENCE` liste, séparées par des virgules, les audiences
acceptées : un jeton passe s'il en porte au moins une. Par défaut, c'est
`nemeton-claude`, l'audience historique du client Keycloak de claude.ai.
L'audience cible est `nemeton-mcp`, qui désigne le serveur lui-même :
chaque client MCP (claude.ai aujourd'hui, d'autres demain) a son propre
client Keycloak, et chacun ajoute `nemeton-mcp` à ses jetons. Migration sans
coupure :

1. Dans Keycloak, ajouter au client `nemeton-claude` un mappeur d'audience
   `nemeton-mcp`, en gardant l'ancien (le modèle
   `client-nemeton-claude.json` porte déjà les deux).
2. Sur le serveur, `NEMETON_MCP_AUDIENCE=nemeton-mcp,nemeton-claude`, puis
   `systemctl restart nemetonmcp`.
3. Quand tous les jetons en circulation portent `nemeton-mcp` (au plus la
   durée de vie d'une session Keycloak), retirer le mappeur
   `nemeton-claude` et passer à `NEMETON_MCP_AUDIENCE=nemeton-mcp`.

### Migration depuis nemetonclaude (avant 0.8.0)

- Paquet R : `remotes::install_github("pobsteta/nemetonmcp", subdir = "r")`,
  puis `remove.packages("nemetonclaude")`.
- Service : renommer `/etc/nemeton-claude.env` en `/etc/nemetonmcp.env`,
  installer `deploiement/nemetonmcp.service` à la place de
  `nemeton-claude.service` (`systemctl disable --now nemeton-claude`, puis
  `systemctl enable --now nemetonmcp`).
- Variables : `NEMETON_CLAUDE_*` devient `NEMETON_MCP_*`. Les anciennes sont
  encore lues, avec un avertissement, quand les nouvelles manquent.
- Plugin : `claude plugin marketplace add pobsteta/nemetonmcp`, puis
  `claude plugin install nemeton@nemetonmcp` ; l'ancienne marketplace
  `nemetonclaude` peut être retirée.
- Erreurs : les classes `nemetonclaude_*` deviennent `nemetonmcp_*`. La vue
  Plan d'actions reconnaît les deux, mais une vue Plan publiée avant 0.8.0
  doit être republiée pour signaler les modifications concurrentes.
- Le nom du serveur MCP (`nemeton`), celui du plugin et le client Keycloak
  `nemeton-claude` ne changent pas.

## Tout essayer d'un coup

```bash
outils/essayer.sh          # connecteur R (installe nemetonshiny >= 1.0.0 si besoin),
                           # tests des vues, puis aperçu sur http://localhost:8765
outils/essayer.sh claude   # Claude Code avec le plugin chargé
```

Étapes séparées : `outils/essayer.sh r`, `vues`, `apercu` (`--help` pour le
détail).

## Essayer les vues sans nemeton

```bash
npm install
npm run exemples              # régénère clients/claude/vues/exemples/ (données fictives)
node outils/assembler-vue.mjs atlas clients/claude/vues/exemples/atlas .apercu/atlas   # idem calcul, plan, selection
npx serve .apercu             # puis ouvrir /atlas/ et /selection/
npm test                      # tests unitaires puis de bout en bout (Chromium)
```

Côté R :

```bash
cd r && Rscript -e 'devtools::test()'
```

## Vérification et versions

À chaque PR et sur `main`, le workflow **CI** vérifie :

- que la version est la même dans `r/DESCRIPTION`, `package.json`,
  `clients/claude/.claude-plugin/plugin.json` et `NEWS.md` (`npm run versions`) ;
- les vues : tests unitaires du moteur et des outils avec couverture
  (`npm run test:unitaires`, `npm run couverture`), tests de bout en bout dans
  Chromium (`npm run test:vues`) ;
- le connecteur R : `R CMD check` sans avertissement, tests testthat,
  couverture (covr).

Quand la CI passe sur `main`, le workflow **release** publie une version
calendaire `AAAA.M.N`, comme marculus (`vAAAA.MM.N`) : année et mois UTC du
jour de la release, `N` compteur du mois parmi les étiquettes `v*`, qui repart
à 1 au changement de mois (`2026.11.1`, `2026.11.2`, … `2026.11.10`, puis
`2026.12.1`).

| Étiquette de la PR | Version |
| --- | --- |
| aucune (ou toute autre) | suivante du mois, `2026.11.1` → `2026.11.2` |
| `version:aucune` | pas de version |

Les étiquettes `version:mineure` et `version:majeure` n'ont plus d'effet. Le
mois s'écrit sans zéro initial (`2027.1.1`, pas `2027.01.1`) : semver
(`package.json`, `plugin.json`) l'interdit et R le retire de toute façon
(`packageVersion()`). Les anciennes versions `0.*` restent ; toute version
calendaire est plus grande (`2026.11.1` > `0.9.3` pour R comme pour semver).

Il écrit la version dans les quatre fichiers, ajoute à `NEWS.md` le titre des
PR fusionnées depuis la version précédente, pousse le commit « Version
AAAA.M.N », pose l'étiquette `vAAAA.M.N` et crée la release GitHub.
`node outils/version.mjs suivante` affiche la prochaine version. Une version
écrite à la main dans la PR (`node outils/version.mjs monter`) est publiée
telle quelle. Les PR sont fusionnées en « squash » : leur titre devient la ligne de
`NEWS.md`.

## Limites connues

- La capacité `mcp` d'un artéfact vers `host:nemeton` ne répond que dans
  l'application Claude de bureau où le serveur est installé, et pour le
  propriétaire de l'artéfact. Les vues préfèrent le connecteur distant quand
  le lecteur l'a ajouté ; sans l'un ni l'autre, elles restent lisibles et
  passent par la conversation (liste d'IDU à copier, état de calcul figé, pas
  de valeur brute à la demande).
- Le connecteur distant est un seul processus R : il traite les requêtes une
  à une. Un appel long (cadastre d'une grande commune) fait attendre les
  autres ; les calculs, eux, tournent dans des processus détachés.
- Sous systemd, les calculs détachés restent dans le groupe de contrôle du
  service : un `systemctl restart nemetonmcp` les tue (voir le commentaire
  `KillMode` de `deploiement/nemetonmcp.service`).
- Le connecteur distant ne sert pas nemetonshiny : sans
  `NEMETON_MCP_APP_URL`, l'outil `url_app` rend l'erreur `app_indisponible`
  plutôt qu'un lien vers `127.0.0.1`. Avec elle, le lien pointe vers l'URL
  publique de l'application.
- Avec le connecteur distant, Claude télécharge les fichiers des vues par les
  liens `urls` avant de les publier : cela suppose un environnement avec
  fichiers (Claude Code). Dans une conversation claude.ai sans fichiers, les
  données d'une vue doivent passer par l'option `inclure_geojson` (moins de
  2 Mo).
- Le cœur nemeton déclare aujourd'hui 41 sous-indicateurs, et non 31 comme
  dans le brief. Les vues lisent le catalogue joint aux données et s'adaptent
  au nombre réel.
- Le plan d'actions ne s'écrit pas pendant que nemetonshiny édite le
  projet (verrou d'édition de l'application) : la vue le dit et l'on
  réessaie après fermeture. L'import du martelage Marculus reste dans
  nemetonshiny.
- Les cartes du lot 4 montrent ce que nemetonshiny a déjà calculé (FORDEAD,
  FAST, RECONFORT, ICD, accessibilité, régénération) ; `vue_rasters` ne relance
  aucun calcul et indique, pour chaque groupe manquant, l'onglet de
  nemetonshiny qui le produit. Les séries par pixel restent dans
  nemetonshiny.
