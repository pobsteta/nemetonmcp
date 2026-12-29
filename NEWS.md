# nemetonmcp (en cours)

- Versions comme nemeton : `.9000` entre deux versions, plus de version posée
  par la CI après une fusion ; publication par une PR qui pose la version
  stable (mission 399).

# nemetonmcp 2026.12.5 (2026-12-29)

- fix(rasters): chiffres ICD par année, classement sur l'alerte, année abîmée dite, mise en page (mission 405)
- test(fonds): le sélecteur avec un Leaflet factice (mission 405)
- test(contrat): icd_poids_defaut sans argument (mission 405)
- test(contrat): lecteurs de l'ICD du cœur (mission 405)
- docs: fonds de carte et ICD ; contours lisibles sur la photo (mission 405)
- feat(vues): fonds de carte sur le PC (OSM, OpenTopoMap, IGN) et carte de l'ICD (mission 405)

# nemetonmcp (en cours)

- feat(vues): sur le PC, choix du fond de carte (simple, OpenStreetMap, OpenTopoMap, photo aérienne et Plan IGN) et transparence des parcelles ; rien ne change sur claude.ai (mission 405)
- feat(rasters): carte de l'ICD, une image par année, l'année provisoire et les avertissements de l'application (mission 405)
- fix(rasters): raisons des couches absentes affichées dans la page des cartes ; un message en UTF-8 invalide ne fait plus tout perdre (mission 405, restes de la 393)
- fix(rasters): chiffres de l'ICD par année, fiche et classement suivent le curseur ; seules les parts en alerte ou au-delà classent une unité (RECONFORT : hors « sain ») ; année abîmée dite illisible, source écrite, chevauchements corrigés (mission 405)

# nemetonmcp 2026.12.4 (2026-12-29)

- fix(rasters): masques FAST du rangement par méthode, couche d'accessibilité illisible dite, raisons sans chemin, marge métrique (mission 393)
- fix(rasters): une couche ou des unités en défaut ne font plus perdre les autres cartes ; premier rendu sans manifeste (mission 393)

- fix(rasters): une couche en défaut ne fait plus perdre les autres cartes : elle est listée dans `absentes` avec sa raison ; des unités de gestion illisibles sont signalées (`absentes.unites`) et les cartes sortent sans elles (mission 393)
- fix(rasters): les masques FAST sont lus dans le rangement par méthode du cœur (`fast/alert_mask_<source>`, et `fordead/<source>`, `reconfort/<source>`), l'ancien restant lu (mission 393)
- fix(rasters): une couche d'accessibilité illisible est listée dans `absentes` avec sa raison ; aucune raison ne porte de chemin local ; la marge autour des unités reste en mètres quand s2 est coupé (mission 393)
- fix(rasters): le premier rendu d'un projet, sans `rasters.json` précédent, n'échoue plus (mission 393)

# nemetonmcp 2026.12.3 (2026-12-23)

- docs: badge méthode cliquable vers le site de la méthode

# nemetonmcp 2026.12.2 (2026-12-23)

- docs: badge méthode Impératrice

# nemetonmcp 2026.12.1 (2026-12-01)

- feat(rasters): repli sur l'autre source Sentinel-2, étiqueté (mission 126) (#41)

# nemetonmcp 2026.11.15 (2026-11-30)

- feat(distant): préparer le déploiement du connecteur sur le VPS Hostinger (mission 125) (#40)

# nemetonmcp 2026.11.14 (2026-11-30)

- fix(rasters): dossiers du suivi sanitaire par source (mission 111) (#39)

# nemetonmcp 2026.11.13 (2026-11-18)

- nemeton 2026.11.32-34 : froid d'hiver du cœur, W1 sources, avertissement microclimf (briefs 2026-11-16, mission 017) (#38)

# nemetonmcp 2026.11.12 (2026-11-18)

- Test de contrat nemeton → nemetonmcp (mission 016) (#37)

# nemetonmcp 2026.11.11 (2026-11-16)

- chore(claude): plugin imperatrice et commande de tests versionnée (#36)

# nemetonmcp 2026.11.10 (2026-11-16)

- nemetonshiny 2026.11.2 : versions minimales, synthese$indicateurs_perimes (#35)

# nemetonmcp 2026.11.9 (2026-11-15)

- regen_essences : essences éligibles aux aides de l'État en BFC (#34)

# nemetonmcp 2026.11.8 (2026-11-15)

- regen_essences : climat observé dit, essences gélives écartées (#33)

# nemetonmcp 2026.11.7 (2026-11-15)

- Ajoute l'outil chercher_connaissances (corpus documentaire RAG, avec citations) (#32)

# nemetonmcp 2026.11.6 (2026-11-15)

- Ajoute l'outil regen_essences (essences de régénération par UGF) (#31)

# nemetonmcp 2026.11.5 (2026-11-15)

- Ajoute l'outil alertes_sanitaires (alertes de dépérissement par UGF) (#30)

# nemetonmcp 2026.11.4 (2026-11-15)

- Journal des durées : une ligne JSON par appel d'outil MCP (#29)

# nemetonmcp 2026.11.3 (2026-11-15)

- Fiche : UGF comptées sans les scores, scores « à recalculer » quand les indicateurs sont périmés (#28)

# nemetonmcp 2026.11.2 (2026-11-15)

- Adaptation à nemetonshiny 2026.11 : erreurs isError, jeton, outils longs (#27)

# nemetonmcp 2026.11.1 (2026-11-13)

- Versions calendaires AAAA.M.N, comme marculus (#26)

# nemetonmcp 0.9.4 (2026-11-13)

- Fige Remotes: sur nemetonshiny v2026.10.18 (#25)

# nemetonmcp 0.9.3 (2026-11-13)

- Cartes : contexte grisé hors des unités de gestion (#24)

# nemetonmcp 0.9.2 (2026-11-13)

- Cartes : coupes rases (sol nu FORDEAD) en blanc pur (#23)

# nemetonmcp 0.9.1 (2026-11-13)

- Vues : GeoJSON publiés en .geo.json, retouches de la vue Cartes (#22)

# nemetonmcp 0.9.0 (2026-11-13)

- Lot 4 : rasters pré-rendus et vue Cartes du projet (#21)
- Atlas : les notes _norm viennent de nemetonshiny, le complément reste en filet (#20)

# nemetonmcp 0.8.2 (2026-10-24)

- Ajoute l'outil fiche_projet (fiche en cache et bloc display_report) (#19)

# nemetonmcp 0.8.1 (2026-10-24)

- Document d'architecture Nemeton × LLM (#17)

# nemetonmcp 0.8.0 (2026-10-24)

- Le paquet R nemetonclaude devient nemetonmcp (dépôt pobsteta/nemetonmcp) :
  `remotes::install_github("pobsteta/nemetonmcp", subdir = "r")`, serveur
  lancé par `nemetonmcp::serveur_mcp()` ou `nemetonmcp::serveur_mcp_distant()`.
- Variables d'environnement `NEMETON_CLAUDE_*` renommées `NEMETON_MCP_*`.
  Les anciennes sont encore lues, avec un avertissement, quand les nouvelles
  manquent.
- Classes d'erreur `nemetonclaude_*` renommées `nemetonmcp_*`, options R
  `nemetonclaude.*` renommées `nemetonmcp.*`, cache des vues sous
  `~/.cache/R/nemetonmcp/`. La vue Plan d'actions reconnaît les deux noms du
  conflit ; une vue Plan publiée avant 0.8.0 doit être republiée.
- Connecteur distant : `NEMETON_MCP_AUDIENCE` accepte une liste d'audiences
  (un jeton passe s'il en porte une), pour migrer de `nemeton-claude` vers
  `nemeton-mcp` sans coupure. Le modèle de client Keycloak porte les deux
  mappeurs ; l'audience par défaut reste `nemeton-claude`.
- Déploiement : `nemetonmcp.service` et `/etc/nemetonmcp.env` remplacent
  `nemeton-claude.service` et `/etc/nemeton-claude.env`.
- Le plugin Claude Code, ses vues et son skill sont rangés sous
  `clients/claude/`. La marketplace s'appelle `nemetonmcp` :
  `claude plugin marketplace add pobsteta/nemetonmcp`, puis
  `claude plugin install nemeton@nemetonmcp`. Le serveur MCP et le plugin
  gardent le nom `nemeton`.

# nemetonmcp 0.7.2 (2026-10-24)

- Rename project from nemetonClaude to nemetonmcp

# nemetonmcp 0.7.1 (2026-10-12)

- Atlas : calcule les notes des sous-indicateurs quand nemetonshiny ne les enregistre pas (#16)

# nemetonmcp 0.7.0 (2026-10-12)

- Atlas : relit les résultats au connecteur à l'ouverture, sans republication (#15)
- Skill nemeton-vues : réécrire le <title> de la copie avant de publier (#14)

# nemetonmcp 0.6.0 (2026-10-12)

- Déclare le dépôt comme marketplace Claude Code (installation durable du plugin) (#13)

# nemetonmcp 0.5.0 (2026-10-10)

- Expose croiser_onf et appliquer_ugf (UGF depuis le parcellaire ONF) (#12)
- Retire un fichier de diagnostic testthat commité par erreur (#11)

# nemetonmcp 0.4.0 (2026-10-07)

- Propose le GeoPackage au téléchargement dans l'Atlas, comme le CSV (#10)

# nemetonmcp 0.3.1 (2026-10-07)

- Affiche « UGF n » pour les UGF qui gardent leur nom cadastral (#7)

# nemetonmcp 0.3.0 (2026-10-07)

- Lot 3 : plan d'actions partagé (#6)

# nemetonmcp 0.2.0 (2026-10-06)

- Lot 2 : connecteur distant (HTTP, Keycloak) et vue Calcul (#5)
- Passe les actions GitHub en Node.js 24 et fixe Ubuntu 24.04 (#4)

# nemetonmcp 0.1.0 (2026-10-06)

Première version : lot 1 du brief `specs/BRIEF-visualisation-nemeton-claude.md`.

- Connecteur MCP étendu : les 8 outils de nemetonshiny, plus
  `chercher_commune`, `parcelles_commune`, `creer_projet`, `vue_atlas`,
  `contexte_carto` et `detail_indicateur`.
- Moteur commun des vues (`nemeton-view.js`, `nemeton-view.css`), vue
  Sélection des parcelles et vue Atlas du projet.
- Skill du plugin `nemeton-vues`.
- `outils/essayer.sh` pour tout essayer d'un coup.
- Intégration continue (tests R, `R CMD check`, tests unitaires et de bout en
  bout des vues, couverture), versions alignées et publication automatique des
  versions.
