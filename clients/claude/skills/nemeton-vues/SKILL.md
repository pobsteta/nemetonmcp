---
name: nemeton-vues
description: Créer un projet nemeton et publier ses vues interactives dans Claude (Sélection des parcelles, Calcul en cours, Atlas du projet, Plan d'actions partagé, Cartes du projet : santé des forêts, accessibilité, régénération) à partir du connecteur MCP nemeton, local ou distant. À utiliser dès qu'un utilisateur parle de diagnostiquer une forêt, de créer un projet nemeton, de choisir des parcelles cadastrales, de lancer ou suivre un calcul, de voir, explorer ou partager les résultats d'un projet (familles, indicateurs, carte, radar), de planifier des actions sylvicoles (éclaircie, plantation, martelage Marculus), ou de voir le dépérissement (FORDEAD, FAST, RECONFORT, ICD), l'accessibilité au débardage ou le climat de la régénération sur une carte.
---

# Vues nemeton dans Claude

Le connecteur MCP **nemeton** calcule ; les artéfacts Claude affichent. Le
connecteur est le seul à parler à nemeton : Claude appelle ses outils, publie
une vue avec les fichiers qu'ils écrivent, et la vue relit le connecteur en
direct quand elle le peut (capacité `mcp`).

Le connecteur existe sous deux formes, avec les mêmes outils :

| Forme | Dans cette session | Dans le manifeste d'une vue | Qui la vue peut appeler |
| --- | --- | --- | --- |
| **Locale** (stdio, plugin) | outils `mcp__nemeton__*` | `host:nemeton` | le propriétaire de l'artéfact, dans l'app Claude de bureau |
| **Distante** (HTTP + Keycloak, connecteur claude.ai) | outils `mcp__<segment>__*` d'un connecteur claude.ai nemeton | le segment `<segment>` (résolu en nom affiché à la publication) | tout lecteur qui a ajouté ce connecteur avec son compte Keycloak, sur le web, le mobile ou le bureau |

Déclarer dans le manifeste **les serveurs nemeton présents dans cette
session** (l'un, l'autre ou les deux) ; la vue choisit seule celui qui répond,
le distant d'abord (`NV.connecter`).

Référence : `specs/BRIEF-visualisation-nemeton-claude.md`.

## Quand ouvrir quelle vue

| L'utilisateur… | Vue | Outils |
| --- | --- | --- |
| veut créer un projet, nomme une commune ou sa forêt | **Sélection** (`vues/selection/`) | `chercher_commune` → `parcelles_commune` → (vue) `creer_projet` |
| veut voir, explorer ou partager les résultats d'un projet calculé | **Atlas** (`vues/atlas/`) | `vue_atlas`, `contexte_carto` (facultatif), `detail_indicateur` (depuis la vue) |
| lance ou attend un calcul | **Calcul** (`vues/calcul/`) | `lancer_calcul`, `etat_calcul` (suivi depuis la vue), `annuler_calcul` |
| veut planifier, valider ou partager des actions sylvicoles | **Plan d'actions** (`vues/plan/`) | `plan_actions`, `ajouter_action`, `modifier_action`, `supprimer_action`, `profils_experts`, `exporter_marculus` |
| veut voir le dépérissement (FORDEAD, FAST, RECONFORT), l'accessibilité au débardage ou le climat de la régénération | **Cartes du projet** (`vues/rasters/`) | `vue_rasters` |
| pose une question rapide sur un projet calculé (« où en est Couchey ? », « ses points faibles ? ») | conversation | `fiche_projet` : score, NDP, familles classées, points forts et faibles, plan résumé, état du calcul, phrase `texte` ; relue en cache tant que rien ne change. Sans indicateurs (`scores_a_calculer`, `indicateurs_perimes` après une modification des UGF), elle donne quand même les UGF, la surface et le plan : dire « scores à recalculer » et proposer `lancer_calcul`, jamais un score de 0. Ouvrir l'Atlas seulement si l'utilisateur veut la carte |
| demande l'état sanitaire (« des alertes de dépérissement à Couchey ? », « quelles parcelles souffrent ? ») | conversation | `alertes_sanitaires` : UGF en alerte forte ou modérée, avec leurs motifs (FORDEAD surface et date de première anomalie, FAST très forte, RECONFORT), couches lues et leur date, `texte` à reprendre. Les coupes rases (sol nu) sont signalées, jamais comptées en alerte. Les masques FAST sont relatifs (quartiles) : ne pas les présenter seuls comme un dépérissement. Proposer la vue Cartes si l'utilisateur veut voir où |
| demande quelles essences replanter ou favoriser (« quoi planter parcelle 50 ? », « essences d'avenir à Couchey ») | conversation | `regen_essences` (`ug` pour une seule UGF) : essences classées par aptitude 0-100 avec leur facteur limitant, priorité de régénération de l'UGF, `texte`. Classement déterministe du cœur, sans l'axe d'ombrage, sur le climat **observé** (étés rejoués sous couvert, `climat`), pas sur une projection : le dire. Les essences gélives sont écartées par le filtre du cœur sur le **minimum décennal** de chaque UGF (`ecartees_froid`, `climat.tmin_decennale_c`) ; `regen_essences` ne calcule rien : ce minimum (≈ 15 min, E-OBS) se calcule une fois par projet avec `lancer_froid_hiver` (tâche de fond). Sans lui, `regen_essences` rend une erreur (`froid_absent`, `froid_en_cours`, `froid_indisponible`) et **aucun classement** : lancer `lancer_froid_hiver`, dire à l'utilisateur d'attendre quelques minutes, puis réessayer. `climat.seuil_froid_c`, `tmin_hiver_c` et `annees_hiver` sont dépréciés (informatifs). Rapporter `avertissements` à l'utilisateur (`d_tmax` négatif : une seule année simulée par catégorie ; gel tardif sur deux printemps : fragile ; `confiance` mesure les traits de l'essence, pas la station) et présenter des essences à égalité d'aptitude comme ex aequo ; `non_mediterraneenne` donne la meilleure essence hors climat méditerranéen quand elle n'est pas dans le classement. Par défaut (`aides = true`), seules les essences éligibles en essence objectif aux aides de l'État en Bourgogne-Franche-Comté sont classées (arrêté régional MFR, `aides`) ; les mieux notées qui ne le sont pas sont dans `hors_objectif_aides` (accompagnement seulement ou hors liste). `aides = false` donne le classement écologique seul ; chaque essence porte `aides_bfc`. À présenter comme une aide à la décision, pas comme une prescription. Sans analyse de régénération (`regeneration_absente`), proposer `url_app` vers l'onglet Régénération |
| pose une question de fond (sylviculture, réglementation, essences, méthode d'un indicateur) | conversation | `chercher_connaissances` (filtres `familles`, `profil`) : citer les documents par leur `ref` `[^n]` et reprendre le bloc `citations` ; ne rien affirmer que les extraits ne disent pas. Si `n_documents = 0` ou `connaissances_indisponibles`, répondre en le disant, sans inventer de source |
| veut un rapport, un GeoPackage | conversation | `generer_rapport` (pièce officielle, PDF ; tâche de fond : rend un `job_id`, le chemin du PDF, et son lien `urls` avec le connecteur distant, arrivent dans `etat_calcul` quand `statut = termine`, après une à quatre minutes), `exporter_gpkg` (connecteur distant : lien `urls` ; avec `zip = true`, le GeoPackage zippé en base64, que la vue Atlas propose au téléchargement comme le CSV) |
| veut des UGF numérotées comme les parcelles forestières ONF | conversation | `croiser_onf`, puis `lancer_calcul` (voir « UGF depuis le parcellaire ONF ») |
| veut éditer les unités de gestion | application nemetonshiny | `url_app` ; `appliquer_ugf` pour un découpage déjà prêt en fichier |

## UGF depuis le parcellaire ONF

En forêt publique, l'unité de gestion est la parcelle forestière ONF.
`croiser_onf(projet, purger)` construit les UGF du projet à partir du
parcellaire ONF recalé sur le cadastre, qui n'est jamais déformé : chaque UGF
porte sa forêt et son n° de parcelle (`onf_foret_id`, `onf_parcelle`…).

1. Demander s'il faut **retirer les parcelles hors régime forestier**
   (`purger = true` : privées selon la DGFiP, couvertes par l'ONF sous le seuil
   du projet, ou hors parcellaire ONF). Sans réponse, `purger` vaut le réglage
   du projet. Retirer des parcelles change le projet : le dire avant d'appeler.
2. **Premier appel (aperçu)** : `croiser_onf(projet, purger)` sans jeton
   n'écrit rien. Il prend 40 à 70 s, jusqu'à environ 160 s à froid (le fichier
   DGFiP est téléchargé une fois pour toutes) : prévenir l'utilisateur de
   l'attente. Il rend l'erreur `confirmation_requise` avec `apercu`
   (`ecartees`, `n_ecartees`, `n_retenues`) et un `jeton`.
3. Montrer l'aperçu (parcelles qui quitteraient le projet) et demander
   confirmation. **Seulement si l'utilisateur confirme**, rappeler
   `croiser_onf` avec les mêmes arguments et le `jeton` (usage unique,
   10 minutes). Le second appel lance le croisement en tâche de fond et rend
   aussitôt un `job_id`.
4. Suivre `etat_calcul(projet)` (`type = onf`) jusqu'à `statut = termine`,
   puis résumer le résultat : `n_ugf`, `n_parcelles`, `n_cad` (UGF hors
   ONF, `cad~<idu>`), et la liste `ecartees` avec raison (`privee`,
   `couverture`, `hors_onf`) et propriétaire. Une parcelle écartée à tort se
   réintègre dans nemetonshiny (onglet Sélection) avant de recroiser.
5. `indicateurs_perimes = true` : proposer `lancer_calcul`, puis l'Atlas.

`appliquer_ugf(projet, fichier, remplacer)` remplace les UGF par celles d'un
GeoPackage ou d'un GeoJSON de tènements **lisible par le serveur** (colonnes
`idu` et `label_ugf`, `onf_*` facultatives), au **chemin absolu** (le chemin
fait partie de l'empreinte du jeton). Même protocole en deux temps : l'aperçu
(`n_ugf_remplacees`, `n_ugf_nouvelles`) et un jeton, puis l'écriture avec le
jeton si l'utilisateur confirme. Rien n'est écrit si un IDU est inconnu ou si
une parcelle n'est pas exactement pavée.

**Un seul job par projet** : pendant un calcul, un rapport ou un croisement
ONF, un second lancement rend `calcul_en_cours`. Un rapport ou un croisement
ne s'annule pas (`annuler_calcul` rend `annule = false`).

Les réglages du croisement (couverture minimale, tolérance d'accrochage,
seuils de rattachement) sont ceux du projet, dans nemetonshiny (Paramètres,
bloc ONF).

## Parcours « créer son premier projet »

1. Demander le département et la commune si l'utilisateur ne les a pas donnés.
2. `chercher_commune(departement, nom)`.
   - `choix_requis = false` : la commune est dans `commune` ; continuer.
   - `choix_requis = true` : **proposer les candidats** (nom, code postal,
     type) et laisser l'utilisateur choisir. Ne jamais choisir à sa place, même
     pour un homonyme moins peuplé ou une commune déléguée.
   - Prendre ensuite `insee_cadastre` (commune nouvelle pour une commune
     déléguée), pas `insee`.
3. `parcelles_commune(insee = <insee_cadastre>)`. L'outil écrit les fichiers
   dans `dossier` et rend leurs chemins dans `fichiers`.
4. Publier la vue Sélection (voir « Publier une vue ») avec :
   - `selection.json` ← `fichiers.selection`
   - `commune.geojson` ← `fichiers.commune` (si présent)
   - `sections.geojson` ← `fichiers.sections`
   - `parcelles.geojson` ← `fichiers.parcelles` en mode `complet` ;
     en mode `par_section`, un fichier `sections/<S>.geojson` par entrée de
     `sections_fichiers` (la vue les charge au clic sur la section).
   - Capacités : `{"mcp": {"servers": [{"server": <serveur nemeton>, "tools": ["creer_projet", "lancer_calcul"]}]}}`,
     une entrée par serveur nemeton de la session (voir plus haut).
5. L'utilisateur clique ses parcelles et valide :
   - **dans l'app de bureau** avec le serveur nemeton : la vue appelle
     `creer_projet` elle-même et affiche l'identifiant ;
   - **ailleurs** (navigateur, mobile, lien partagé) : la vue affiche la liste
     des IDU à copier ; quand elle arrive dans la conversation, appeler
     `creer_projet(nom, insee, parcelles)` avec cette liste.
6. Enchaîner sur le parcours « Calcul ».

## Parcours « Calcul »

1. `lancer_calcul(projet)` (si la vue Sélection ne l'a pas déjà fait), puis
   un premier `etat_calcul(projet)`.
2. Écrire dans le dossier de travail un `calcul.json` :
   `{"projet": <id>, "nom": <nom du projet>, "etat": <réponse d'etat_calcul>}`.
3. Publier la vue Calcul avec `calcul.json` et les capacités
   `{"mcp": {"servers": [{"server": <serveur nemeton>, "tools": ["etat_calcul", "annuler_calcul", "lancer_calcul"]}]}}`.
   La vue suit `etat_calcul` (environ toutes les 30 s), propose Annuler
   (avec confirmation) et Relancer, affiche le journal en cas d'échec, et
   invite à demander l'Atlas une fois le calcul terminé.
4. Sans connecteur joignable pour le lecteur, la vue montre l'état figé de
   `calcul.json` : suivre alors `etat_calcul` dans la conversation à la
   demande de l'utilisateur, sans boucle d'attente.
5. Quand l'utilisateur revient avec « ouvre l'Atlas de … », enchaîner sur le
   parcours « Atlas ».

## Parcours « Atlas »

1. `vue_atlas(projet, langue)` : écrit `atlas.geojson` (une entité par UG,
   en-tête `nemeton` avec score global, NDP, confiance φ et catalogue des
   familles). Erreur `nemetonshiny_sans_indicateurs` : proposer `lancer_calcul`.
   Erreur `nemetonshiny_projet_ambigu` : proposer les `candidats`.
2. Facultatif : `contexte_carto(projet)` pour les routes et l'hydrographie
   (fond vectoriel, les tuiles étant bloquées).
3. Publier la vue Atlas avec :
   - `atlas.geojson` ← `fichier` de `vue_atlas`
   - `contexte.geojson` ← `fichier` de `contexte_carto` (si présent)
   - Capacités : `{"mcp": {"servers": [{"server": <serveur nemeton>, "tools": ["vue_atlas", "detail_indicateur", "exporter_gpkg", "profils_experts"]}]}, "sample": {}, "downloads": true}`.
   - **Rafraîchissement** : à l'ouverture, la vue redemande `vue_atlas` au
     serveur nemeton qui répond (application de bureau, ou connecteur
     distant dans un navigateur). Si les résultats sont plus récents que
     ceux publiés, elle se redessine. Après un recalcul, il n'est donc pas
     nécessaire de republier pour qui a un serveur nemeton. Republier reste
     nécessaire pour les autres lecteurs (lien partagé sans connecteur).
     `vue_atlas` doit figurer dans `tools`.
4. Résumer en deux ou trois phrases ce que montre l'Atlas (score global,
   familles les plus fortes et les plus faibles, valeurs manquantes) et donner
   le lien.

## Parcours « Plan d'actions »

Le plan est celui du projet nemeton, le même que dans nemetonshiny (avec son
historique) : la vue le lit et l'écrit par le connecteur, il n'y a pas de
seconde copie.

1. `plan_actions(projet)` : écrit `plan.geojson` (les unités de gestion, avec
   leurs scores de familles) et rend le plan. Écrire sa réponse telle quelle
   dans le dossier de travail sous le nom `plan.json`.
2. Facultatif : `contexte_carto(projet)` pour les routes et l'hydrographie.
3. Publier la vue Plan avec `plan.json`, `plan.geojson` (← `fichier`) et
   `contexte.geojson`, et les capacités
   `{"mcp": {"servers": [{"server": <serveur nemeton>, "tools": ["plan_actions", "ajouter_action", "modifier_action", "supprimer_action", "profils_experts", "exporter_marculus"]}]}, "sample": {}, "downloads": true, "comments": {"composer_only": true}}`.
4. La vue suit le plan (environ 30 s) : calendrier en vue simple ; tableau,
   kanban des statuts, quantités et historique en vue experte (bascule
   mémorisée par lecteur). Les rôles `gestionnaire` et `admin` modifient,
   `lecteur` consulte et commente (commentaires claude.ai ancrés sur une
   action).

**Claude propose, une personne valide.** Une action suggérée par Claude,
depuis la vue (bouton « Proposer des actions avec Claude ») ou dans la
conversation, entre au plan en statut `proposee` avec
`source = {origine: "claude", extrait_texte: <justification>}`. Elle
s'affiche en ambre jusqu'à ce qu'une personne la valide (`validee`) ou
l'écarte (`abandonnee`). Ne jamais valider, planifier ou réaliser une action
à la place de l'utilisateur.

Dans la conversation :
- lire le plan avec `plan_actions(projet, geojson = false)` ;
- passer les années civiles (`annee: 2030`), pas les décalages ;
- **écrire en deux temps** : `ajouter_action`, `modifier_action` et
  `supprimer_action` n'écrivent rien au premier appel ; ils rendent
  `confirmation_requise` avec un `apercu` de l'opération et un `jeton`. Dire à
  l'utilisateur ce qui va être écrit et, seulement s'il confirme, rappeler
  l'outil avec les mêmes arguments et le `jeton`. Les vues refont l'appel
  avec le jeton d'elles-mêmes : la personne a déjà validé dans la vue ;
- pour modifier, passer `attendu = <version>` lue dans `plan_actions` :
  l'erreur `conflit` signale que quelqu'un a modifié l'action
  entre-temps et porte sa version actuelle dans `candidats` ;
- préférer le statut `abandonnee` à `supprimer_action` pour garder la trace
  au tableau.

`exporter_marculus(projet)` produit le paquet terrain (un GeoPackage par
action de martelage et le `.marsync`), à télécharger par le lien `urls` ;
le plan ne change pas. Le retour du martelage s'importe dans nemetonshiny.

## Parcours « Cartes du projet » (santé, accessibilité, régénération)

La vue montre les rasters que nemetonshiny a **déjà calculés** dans le projet
(onglets Suivi sanitaire, Accessibilité, Régénération). `vue_rasters` ne
relance aucun calcul : il les pré-rend en PNG géoréférencés.

1. `vue_rasters(projet, theme)` avec `theme` = `sante` (« santé des forêts »,
   dépérissement), `accessibilite` ou `regeneration` selon la demande. Le
   premier appel peut prendre une minute (rendu de toutes les couches) ;
   prévenir l'utilisateur. Les suivants relisent le cache tant que les
   rasters n'ont pas changé.
2. Lire `absentes` : chaque groupe manquant (`fordead`, `fast`, `reconfort`,
   `accessibilite`, `regeneration`) porte l'onglet de nemetonshiny qui le
   produit. Si le thème demandé n'a aucune couche, le dire et proposer
   `url_app` plutôt que de publier une vue vide.
   `absentes` peut aussi porter l'identifiant d'une couche en défaut (par
   exemple `acc_porteur` : « libellé : raison ») et `unites` (unités de gestion
   illisibles ou en défaut : cartes sans grisage, statistiques ou contours).
   La page n'affiche pas ces clés : les dire à l'utilisateur.
3. Facultatif : `contexte_carto(projet)` pour les routes et l'hydrographie.
4. Publier la vue Cartes avec :
   - `rasters.json` ← `fichiers.manifeste`
   - `ugs.geo.json` ← `fichiers.ugs` (voir « Extension des GeoJSON »)
   - **chaque image** de `fichiers.images` sous `rasters/<nom du fichier>`
     (le manifeste les cite ainsi : `rasters/fordead_severite.png`,
     `rasters/fordead_severite_20260630.png`…)
   - `contexte.geo.json` ← `fichier` de `contexte_carto` (si présent)
   - Capacités : `{"sample": {}}`. La vue n'appelle pas le connecteur.
   - Titre selon le thème : « Santé des forêts · <projet> »,
     « Accessibilité · <projet> », « Régénération · <projet> ».
5. Résumer ce que montrent les cartes à partir des statistiques du
   manifeste (`par_ug` : part de surface par classe, ou moyenne ; `serie_ug` :
   surface touchée cumulée à chaque date de la frise FORDEAD) : unités les
   plus touchées, évolution, et rappeler que ce sont des détections par
   satellite à confirmer sur le terrain.

Contrat du manifeste : `couches[]` (`id`, `theme`, `libelle`, `source`,
`date`, `legende` de type `classes`, `continu` ou `bivarie`, `image`,
`emprise` `[[sud, ouest], [nord, est]]`, `par_ug`, et pour
`fordead_severite` `frise[]` et `serie_ug`), `variables_ug[]` (valeurs de
régénération par unité, propriétés `regen_*` de `ugs.geojson`), `absentes`,
`theme_initial`. Une classe sans couleur (sain, hors forêt) n'est pas peinte.

Dans la conversation, `vue_rasters(projet, couche, date)` rend une seule
couche (par exemple la sévérité FORDEAD au 30 juin) ; `inclure_png = true`
ajoute l'image en base64.

## Fonds de carte (vues du PC seulement)

Dans les vues ouvertes par victor, l'utilisateur choisit en haut à droite de la
carte : Simple (par défaut), OpenStreetMap (Standard, OpenTopoMap) ou IGN
(Photo aérienne, Plan IGN), et règle le remplissage des parcelles. Sur
claude.ai les images externes sont bloquées : le choix n'y apparaît pas, ne
pas le proposer dans une vue publiée.

## Publier une vue

Chaque vue = sa page (`vues/<vue>/index.html`) + le moteur commun
(`nemeton-view.js`, `nemeton-view.css`) + ses données.

- **Où sont les fichiers** : les chemins `vues/…` partent de la racine du
  plugin, deux niveaux au-dessus du dossier de ce skill
  (`<dossier du skill>/../../vues/`). Installé depuis une marketplace, le
  plugin vit dans `~/.claude/plugins/…`, pas dans le répertoire de travail.
- **Copier avant de publier** : l'outil Artifact ne publie que des fichiers
  du répertoire de travail ou du scratchpad. Copier la page, le moteur et les
  fichiers rendus par les outils (écrits sous `~/.cache/R/nemetonmcp/`)
  dans un dossier du scratchpad propre à la vue (par exemple
  `<scratchpad>/atlas-<projet>/`), puis publier depuis ce dossier. Pour
  mettre la vue à jour, recopier les données au même endroit et republier le
  même fichier : l'URL ne change pas.

- **Premier usage** : publier un artéfact modèle « Moteur nemeton » qui porte
  `nemeton-view.js` et `nemeton-view.css` (fichiers de `vues/moteur/`), et
  noter son URL.
- **Chaque vue** : publier `vues/<vue>/index.html` avec
  `files = {"nemeton-view.js": {artifact: <URL du modèle>, path: "nemeton-view.js"},
  "nemeton-view.css": {artifact: <URL du modèle>, path: "nemeton-view.css"},
  "atlas.geojson": "<chemin rendu par l'outil>", …}`.
  Sans modèle, publier les deux fichiers du moteur directement depuis
  `vues/moteur/`.
- Titre : le nom du projet ou de la commune (« Atlas · Forêt de Velars »,
  « Sélection · Velars-sur-Ouche »). La balise `<title>` de la page
  l'emporte sur le titre passé à la publication : **réécrire `<title>` dans
  la copie** du scratchpad avant de publier, sinon toutes les vues portent le
  même nom dans la galerie.
- **Extension des GeoJSON** : le service d'artéfacts ne sert pas `.geojson`.
  Publier chaque `x.geojson` sous le nom `x.geo.json` (`atlas.geo.json`,
  `plan.geo.json`, `contexte.geo.json`, `ugs.geo.json`…) : le moteur le
  cherche quand `x.geojson` manque. Les `.json` et les images PNG se
  publient tels quels.
- Les fichiers de données ne transitent jamais par la conversation.
  - **Connecteur local** : passer les chemins rendus par les outils.
  - **Connecteur distant** : les chemins sont ceux du serveur. Chaque réponse
    qui en contient porte `urls` (chemin → lien signé, valable
    `urls_expirent_dans_s` secondes, une heure par défaut). Télécharger chaque
    fichier utile dans le dossier de travail (`curl -fsSL -o <fichier> <lien>`)
    et publier ces copies. Un lien expiré : rappeler l'outil.
  - Taille : moins de 5 Mo par GeoJSON (les outils simplifient et découpent
    d'eux-mêmes).
- Rapport et GeoPackage du connecteur distant : donner à l'utilisateur le lien
  de `urls` (téléchargement direct, une heure) plutôt que le chemin.
- Dire à l'utilisateur, à la publication, qui pourra utiliser les fonctions
  vivantes de la vue :
  - `host:nemeton` : seulement le propriétaire de l'artéfact, dans l'app Claude
    de bureau où le serveur est installé ;
  - connecteur distant : tout lecteur qui a ajouté le connecteur nemeton à son
    compte claude.ai et dont le compte Keycloak a un rôle nemeton (`lecteur`
    pour lire, `gestionnaire` ou `admin` pour créer un projet, lancer ou
    annuler un calcul, écrire un export).
  La vue reste pleinement lisible sans (repli : liste d'IDU, état figé du
  calcul, pas de valeur brute à la demande, pas d'export GeoPackage).

## Contrat de données de l'Atlas

Propriétés de chaque entité : `ug_id`, `label`, `groupe`, `surface_ha`,
`label_cadastre`, `label_par_defaut`, `parcelles`, `n_parcelles` ; les
12 `famille_*` (0–100 : `famille_carbone`, `famille_biodiversite`,
`famille_eau`, `famille_air`, `famille_sol`, `famille_paysage`,
`famille_temporel`, `famille_risque`, `famille_social`, `famille_production`,
`famille_energie`, `famille_naturalite`) ; les `indicateur_<code>_<slug>_norm`
(0–100) ; les `.<code>_status` qui expliquent une valeur manquante.

`label` est le nom affiché de l'unité de gestion (UGF). nemetonshiny crée
une UGF par parcelle et lui donne pour nom sa référence cadastrale : tant que
ce nom n'a pas été changé dans l'application, `label` vaut « UGF <n> »
(`label_par_defaut = true`, nom stocké dans `label_cadastre`) et `parcelles`
donne les parcelles en clair (« A 15, A 16 »). Dans la conversation, nommer
les unités comme les vues (« UGF 3, parcelle A 13 ») ; `detail_indicateur`
accepte `ug_id`, le nom stocké ou le nom affiché. Pour de vrais noms, les UGF
se regroupent et se renomment dans nemetonshiny (onglet Unités de gestion).

En-tête `nemeton` : `project_id`, `name`, `global_score`, `ndp_level`,
`ndp_name`, `confidence`, `updated_at`, `langue`, `n_ugf`, `familles`
(score projet par famille) et `catalogue` (familles, colonnes, libellés et
aides FR/EN des sous-indicateurs, lus du cœur nemeton). La vue n'a aucune
liste d'indicateurs codée en dur : le catalogue voyage avec les données.

Une valeur manquante n'est **jamais** un zéro : hachures sur la carte, barre
hachurée, raison tirée de `.<code>_status`.

## Charte

- Thème clair et sombre ; palettes perceptuelles (viridis pour les scores,
  bivariée 5 × 5 pour les compromis).
- Vert `#1B6B1B` réservé à l'action principale ; ambre `#E8A33D` réservé aux
  contenus générés par IA (bloc « Demander à Claude »).
- FR/EN (bascule dans chaque vue), chiffres au format de la langue
  (`68 412,50` en français), WCAG AA, lisible à 400 px.
- Français : vouvoyer l'utilisateur.

## Profils experts

Les profils YAML de nemetonshiny (`inst/experts/`, plus les profils
utilisateur) restent la seule source : `profils_experts(langue)` les sert
(`cle`, `libelle`, `consigne`). L'Atlas et le Plan d'actions les proposent à
côté de « Demander à Claude » et placent la consigne du profil choisi en tête
de la demande. Dans la conversation, quand l'utilisateur annonce son point de
vue (« profil élu local »), lire sa consigne avec `profils_experts` et s'y
tenir.

## Rapport

Le PDF de `generer_rapport` reste la pièce officielle, signée et archivable.
Pour le travail collectif (synthèse commentée, plan d'actions discuté),
proposer en plus un document Claude, sans valeur officielle, qui renvoie au
PDF.

## Erreurs du connecteur

Les erreurs sortent en erreur d'outil (`isError`), au format
`{"ok": false, "classe", "code", "langue", "erreur", "action", "candidats"}`.
Décider sur `code` (la classe sans son préfixe `nemetonshiny_` ou
`nemetonmcp_`) ; `action` est la suite à proposer, en clair. Un job en échec
n'est pas une erreur d'outil : `etat_calcul` rend alors `ok = false` avec
`statut = "echec"` et les mêmes champs.

| Code (classe) | Réponse |
| --- | --- |
| `nemetonmcp_departement_ambigu`, `nemetonshiny_projet_ambigu` | proposer les `candidats` |
| `nemetonmcp_commune_introuvable` | vérifier l'orthographe avec l'utilisateur, ou demander une commune voisine |
| `nemetonshiny_parcelles_introuvables` | signaler les IDU manquants (copie incomplète, autre commune) |
| `nemetonshiny_sans_indicateurs` | proposer `lancer_calcul` |
| `nemetonshiny_projet_ancien` | le projet date d'avant nemetonshiny 1.0 : proposer de le recréer avec les mêmes parcelles |
| `nemetonshiny_calcul_en_cours`, `nemetonshiny_projet_verrouille` | attendre, ou suivre `etat_calcul` ; pour le plan d'actions : le projet est ouvert dans nemetonshiny, réessayer quand il sera fermé |
| `nemetonmcp_action_invalide` | relire le message (unité inconnue, type, année hors horizon) et corriger |
| `nemetonmcp_conflit` | montrer à l'utilisateur la version actuelle (`candidats`) avant de réécrire |
| `nemetonmcp_marculus_vide` | aucune action de martelage dans le plan : rien à exporter |
| `nemetonshiny_onf_echec` | `croiser_onf` : source ONF, cadastre ou DGFiP injoignable, aucune forêt publique ou aucun recoupement ; le projet n'a pas changé |
| `nemetonshiny_idu_inconnu` | `appliquer_ugf` : le fichier cite une parcelle absente du projet ; aucune parcelle n'est créée |
| `nemetonshiny_pavage_invalide` | `appliquer_ugf` : les tènements ne pavent pas exactement les parcelles nommées ; le projet n'a pas changé |
| `confirmation_requise` | montrer `apercu` à l'utilisateur ; rappeler avec `jeton` seulement s'il confirme |
| `jeton_invalide` | jeton inconnu, déjà utilisé, périmé, ou paramètres changés depuis l'aperçu : redemander un aperçu (appel sans jeton) |
| `nemetonmcp_couche_absente` | `vue_rasters` : couche inconnue ou sans frise ; `candidats` liste les couches du projet |
| `nemetonshiny_fichier_invalide` | `appliquer_ugf` : fichier introuvable, illisible ou sans `idu` / `label_ugf` |

Connecteur distant : un outil d'écriture refusé (« réservé aux rôles … ») vient
du rôle Keycloak du compte, pas de nemeton ; le dire à l'utilisateur et
l'orienter vers l'administrateur du realm.
