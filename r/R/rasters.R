# Outil `vue_rasters(projet, couche, date)` : lot 4 du brief. Les rasters du
# projet (sante des forets, accessibilite, climat de la regeneration) sont
# pre-rendus en PNG georeferences, puisqu'un artefact ne peut ni lire un
# GeoTIFF ni charger des tuiles. Chaque PNG est reprojete en Web Mercator
# (EPSG:3857), la projection de Leaflet : pose par `L.imageOverlay` sur son
# emprise WGS84, il tombe juste, sans deformation.
#
# Aucune semantique metier ici : les rasters sont ceux que nemetonshiny a
# deja calcules et mis en cache dans le projet, lus par les lecteurs du coeur
# (`read_fordead_dieback_mask()`, `reconfort_cache_manifest()`...) quand ils
# existent ; palettes et classes sont celles de l'application. Rien n'est
# recalcule : une couche absente est signalee, avec l'onglet de nemetonshiny
# qui la produit.

.TEXTES_RASTERS <- list(
  fr = list(
    sante = "Sant\u00e9 des for\u00eats", accessibilite = "Accessibilit\u00e9",
    regeneration = "R\u00e9g\u00e9n\u00e9ration",
    fordead_severite = "FORDEAD \u00b7 s\u00e9v\u00e9rit\u00e9 du d\u00e9p\u00e9rissement",
    fordead_premiere = "FORDEAD \u00b7 date de premi\u00e8re anomalie",
    fast = "FAST \u00b7 alerte %s (%s)",
    reconfort_score = "RECONFORT \u00b7 score de d\u00e9p\u00e9rissement",
    reconfort_classes = "RECONFORT \u00b7 classes de sant\u00e9",
    reconfort_proba = "RECONFORT \u00b7 probabilit\u00e9 d'atteinte",
    acc_skidder = "D\u00e9busqueur (skidder)", acc_porteur = "Porteur",
    acc_camion_dfci = "D\u00e9fendabilit\u00e9 DFCI (camion)",
    acc_classes_debardage = "Classes de distance de d\u00e9bardage",
    climat = "Climat %s \u00b7 \u0394T\u00b0max \u00d7 \u0394pr\u00e9cipitations",
    icd = "ICD \u00b7 indice de d\u00e9coloration", annee = "Ann\u00e9e", provisoire = "provisoire",
    icd_niv = c("0 \u00b7 normal", "1 \u00b7 surveillance", "2 \u00b7 alerte", "3 \u00b7 alerte forte",
                "4 \u00b7 alerte r\u00e9p\u00e9t\u00e9e"),
    icd_poids = "Poids modifi\u00e9s depuis ce calcul : la carte est celle du dernier calcul, relancez le calcul de l'ICD.",
    icd_coupes = "Coupes rases non retir\u00e9es : aucune couche SUFOSAT n'a servi \u00e0 ce calcul.",
    icd_illisibles = "Ann\u00e9es illisibles : %s.",
    sev = c("sain", "faible", "moyenne", "forte", "sol nu (coupe rase)"),
    fast_cl = c("faible (moins fiable)", "moyenne (moins fiable)", "forte", "tr\u00e8s forte"),
    rec_cl = c("sain", "d\u00e9p\u00e9rissant", "tr\u00e8s d\u00e9p\u00e9rissant"),
    acc = c(parcourable = "Parcourable (engin)", accessible = "Accessible",
            non_accessible = "Non accessible", inaccessible = "Inaccessible",
            inexploitable = "Inexploitable", accessible_cable = "Accessible au c\u00e2ble",
            non_defendable_pente = "Non d\u00e9fendable (pente)",
            defendable_c1 = "D\u00e9fendable, bande 1 (la plus proche)",
            defendable_c2 = "D\u00e9fendable, bande 2", defendable_c3 = "D\u00e9fendable, bande 3",
            hors_foret = "Hors for\u00eat"),
    absente = list(
      fordead = "Lancer FORDEAD dans nemetonshiny (Suivi sanitaire).",
      icd = "Calculer l'ICD dans nemetonshiny (Suivi sanitaire).",
      fast = "Calculer une alerte FAST dans nemetonshiny (Suivi sanitaire).",
      reconfort = "Lancer RECONFORT dans nemetonshiny (Suivi sanitaire).",
      accessibilite = "Lancer l'analyse dans nemetonshiny (Accessibilit\u00e9).",
      regeneration = "Lancer la r\u00e9g\u00e9n\u00e9ration dans nemetonshiny (R\u00e9g\u00e9n\u00e9ration)."),
    source_repli = "%s (repli : %s indisponible)",
    source_ecart = "%s (source d\u00e9clar\u00e9e : %s)",
    regen_var = c(priorite = "Indice de priorit\u00e9", sensibilite = "Sensibilit\u00e9 microclimatique",
                  d_tmax = "\u0394T\u00b0max sous couvert (\u00b0C)", d_vpd = "\u0394VPD sous couvert (kPa)")
  ),
  en = list(
    sante = "Forest health", accessibilite = "Accessibility", regeneration = "Regeneration",
    fordead_severite = "FORDEAD \u00b7 dieback severity",
    fordead_premiere = "FORDEAD \u00b7 date of first anomaly",
    fast = "FAST \u00b7 %s alert (%s)",
    reconfort_score = "RECONFORT \u00b7 dieback score",
    reconfort_classes = "RECONFORT \u00b7 health classes",
    reconfort_proba = "RECONFORT \u00b7 probability of dieback",
    acc_skidder = "Skidder", acc_porteur = "Forwarder",
    acc_camion_dfci = "DFCI defendability (truck)",
    acc_classes_debardage = "Skidding distance classes",
    climat = "%s climate \u00b7 \u0394T\u00b0max \u00d7 \u0394precipitation",
    icd = "ICD \u00b7 discolouration index", annee = "Year", provisoire = "provisional",
    icd_niv = c("0 \u00b7 normal", "1 \u00b7 watch", "2 \u00b7 alert", "3 \u00b7 strong alert",
                "4 \u00b7 repeated alert"),
    icd_poids = "Weights changed since this computation: the map is that of the last run, run the ICD again.",
    icd_coupes = "Clear-cuts not removed: no SUFOSAT layer was used for this computation.",
    icd_illisibles = "Unreadable years: %s.",
    sev = c("healthy", "low", "medium", "high", "bare soil (clear-cut)"),
    fast_cl = c("low (less reliable)", "medium (less reliable)", "high", "very high"),
    rec_cl = c("healthy", "declining", "severely declining"),
    acc = c(parcourable = "Traversable (machine)", accessible = "Accessible",
            non_accessible = "Not accessible", inaccessible = "Inaccessible",
            inexploitable = "Not workable", accessible_cable = "Cable-accessible",
            non_defendable_pente = "Not defendable (slope)",
            defendable_c1 = "Defendable, band 1 (closest)",
            defendable_c2 = "Defendable, band 2", defendable_c3 = "Defendable, band 3",
            hors_foret = "Outside forest"),
    absente = list(
      fordead = "Run FORDEAD in nemetonshiny (Health monitoring).",
      icd = "Compute the ICD in nemetonshiny (Health monitoring).",
      fast = "Compute a FAST alert in nemetonshiny (Health monitoring).",
      reconfort = "Run RECONFORT in nemetonshiny (Health monitoring).",
      accessibilite = "Run the analysis in nemetonshiny (Accessibility).",
      regeneration = "Run regeneration in nemetonshiny (Regeneration)."),
    source_repli = "%s (fallback: %s unavailable)",
    source_ecart = "%s (declared source: %s)",
    regen_var = c(priorite = "Priority index", sensibilite = "Microclimatic sensitivity",
                  d_tmax = "Sub-canopy \u0394T\u00b0max (\u00b0C)", d_vpd = "Sub-canopy \u0394VPD (kPa)")
  )
)

# Couleurs des classes, reprises de nemetonshiny (mod_monitoring_*,
# mod_accessibility) pour que la vue et l'application se lisent pareil.
# Classe 4 (sol nu : coupes rases) en blanc pur, pour la distinguer du
# deperissement (choix de la vue, l'application la peint en noir).
.COULEURS_SEVERITE <- c("#2CA02C", "#FFD27F", "#FF9933", "#D62728", "#FFFFFF")
.COULEURS_FAST <- c("#fee08b", "#fdae61", "#f46d43", "#d73027")
.COULEURS_RECONFORT <- c("#1A9850", "#FF9933", "#D62728")
.COULEURS_ACC <- c(
  parcourable = "#2E7D32", accessible = "#9CCC65", non_accessible = "#C62828",
  accessible_cable = "#2E7D32", inaccessible = "#9E9E9E", inexploitable = "#455A64",
  non_defendable_pente = "#78909C", defendable_c1 = "#2E7D32",
  defendable_c2 = "#FDD835", defendable_c3 = "#FB8C00")
.COULEURS_REPLI <- c("#2E7D32", "#9CCC65", "#FDD835", "#FB8C00", "#C62828",
                     "#6D4C41", "#9E9E9E", "#455A64")

# Plus grand cote d'une image rendue (pixels) : au-dela, le raster est
# agrege avant d'etre colore.
.RASTER_MAX_PX <- 1600L
# Format des entrees du manifeste : a augmenter quand il change, pour que le
# cache des couches (cle `cle`) ne resserve pas d'anciennes entrees.
.FORMAT_RASTERS <- 7L
# Contexte hors des unites de gestion : les rasters de suivi couvrent toute
# la zone de suivi (bien plus large que la foret). Les pixels au-dela des UG
# (plus une marge, pour garder les pixels de bordure) sont peints en gris
# semi-transparent : on voit l'alentour sans le confondre avec la foret.
.MARGE_UG_M <- 20
.OPACITE_CONTEXTE <- 0.35
# Nombre maximal d'images d'une frise temporelle.
.FRISE_MAX <- 24L

.textes_rasters <- function(langue) .TEXTES_RASTERS[[if (identical(langue, "en")) "en" else "fr"]]

# Couleur d'une palette continue nommee (noms de grDevices::hcl.colors, ceux
# de RColorBrewer qu'utilise leaflet dans nemetonshiny).
.rampe <- function(palette, n = 9L, inverser = FALSE) {
  p <- tryCatch(grDevices::hcl.colors(n, palette), error = function(e) grDevices::hcl.colors(n, "viridis"))
  p <- substr(p, 1, 7)
  if (inverser) rev(p) else p
}

#' Colour a vector of raster values (pure function, tested)
#'
#' @param v Numeric values.
#' @param legende A `classes` legend (`classes`: list of `valeur`, `couleur`;
#'   a class without colour is transparent) or a `continu` legend (`min`,
#'   `max`, `couleurs`).
#' @return Character vector of `#RRGGBB` colours, `NA` where transparent.
#' @noRd
.colorer <- function(v, legende) {
  v <- as.numeric(v)
  out <- rep(NA_character_, length(v))
  if (identical(legende$type, "continu")) {
    ok <- is.finite(v)
    if (!any(ok)) return(out)
    t <- (v[ok] - legende$min) / max(legende$max - legende$min, .Machine$double.eps)
    t <- pmin(1, pmax(0, t))
    rampe <- grDevices::colorRamp(unlist(legende$couleurs))
    m <- round(rampe(t))
    out[ok] <- grDevices::rgb(m[, 1], m[, 2], m[, 3], maxColorValue = 255)
    return(out)
  }
  vals <- vapply(legende$classes, function(k) as.numeric(k$valeur), 0)
  cols <- vapply(legende$classes, function(k) k$couleur %||% NA_character_, "")
  idx <- match(v, vals)
  out[!is.na(idx)] <- cols[idx[!is.na(idx)]]
  out
}

# Legende a classes ; `transparentes` : valeurs non peintes (sain, hors foret),
# gardees dans la legende sans couleur pour que la vue les explique.
.legende_classes <- function(valeurs, libelles, couleurs, transparentes = numeric(), concernees = NULL) {
  c(if (!is.null(concernees)) list(concernees = I(concernees)),
  list(type = "classes", classes = lapply(seq_along(valeurs), function(i) {
    list(valeur = valeurs[i], libelle = libelles[i],
         couleur = if (valeurs[i] %in% transparentes) NULL else couleurs[i])
  })))
}

.legende_continue <- function(min, max, palette, inverser = FALSE, format = "nombre", unite = NULL) {
  list(type = "continu", min = min, max = max, couleurs = .rampe(palette, 9L, inverser),
       format = format, unite = unite)
}

# Dossiers du suivi sanitaire dans `cache/layers` : l'ancien nom de chaque
# methode, et la source sur laquelle elle est calee quand le projet n'en
# donne pas (nemeton, s2_source_resoudre()).
.DOSSIERS_SANTE <- c(fordead = "fordead", fast = "fast_alert_mask", reconfort = "reconfort", icd = "icd")
.SOURCE_DEFAUT_SANTE <- c(fordead = "sen2cor", fast = "sen2cor", reconfort = "theia", icd = "sen2cor")
.SOURCES_S2 <- c("sen2cor", "theia")

# Rangement par methode du coeur : `<methode>/<source>` (FAST :
# `fast/alert_mask_<source>`). `source = NULL` : l'ancien dossier sans source,
# deplace (`fast/alert_mask`, `<methode>/ancien`).
.dossier_methode <- function(lay, methode, source = NULL) {
  if (identical(methode, "fast")) {
    return(file.path(lay, "fast", paste(c("alert_mask", source), collapse = "_")))
  }
  file.path(lay, methode, source %||% "ancien")
}
.NOMS_SOURCES_S2 <- c(sen2cor = "Sen2Cor", theia = "Theia")

# Source Sentinel-2 du projet (`metadata.json` : `source_s2`), ou NULL : chaque
# methode prend alors sa source par defaut.
.source_s2_projet <- function(chemin) {
  meta <- tryCatch(suppressWarnings(jsonlite::read_json(file.path(chemin, "metadata.json"))),
                   error = function(e) list())
  s <- meta[["source_s2"]]
  if (is.character(s) && length(s) == 1L && !is.na(s) && s %in% .SOURCES_S2) s else NULL
}

# Disposition des dossiers du suivi sanitaire d'un projet : `par_source`
# (`<dossier>_sen2cor`, `<dossier>_theia`, apres la migration du coeur) ou
# ancienne. Detectee projet par projet, jamais d'apres l'option du processus
# (nemetonmcp tourne dans le sien, ou elle n'est pas allumee). Une seule regle,
# celle du coeur (decision 117) : `nemeton::s2_disposition_projet()`, qui lit le
# marqueur `.migration_source_s2.json`. Sans marqueur, ancienne disposition,
# meme si un dossier suffixe existe.
.disposition_sante <- function(chemin) {
  nemeton::s2_disposition_projet(file.path(chemin, "cache", "layers"))
}

# Source lue dans le chemin reellement utilise (`..._sen2cor/`, `..._theia/`),
# ou NULL pour l'ancien dossier non suffixe : l'etiquette `source_s2` vient du
# dossier lu, jamais de la source declaree.
.source_du_chemin <- function(f, lay = NULL) {
  f <- f[1]
  if (is.null(f) || is.na(f)) return(NULL)
  if (!is.null(lay) && startsWith(f, lay)) f <- substring(f, nchar(lay) + 1L)
  m <- regmatches(f, regexpr("[_/](sen2cor|theia)(/|$)", f))
  if (length(m)) sub("^[_/]([a-z0-9]+).*$", "\\1", m) else NULL
}

# Dossier d'une methode de sante (`fordead`, `fast`, `reconfort`) pour une
# disposition et une source donnees : la seule fonction qui porte ces noms.
# Ancienne disposition : le dossier sans suffixe, sans source. Par source, dans
# l'ordre de lecture du coeur (mission 124) : le dossier de la source declaree
# (celle du projet, a defaut celle de la methode), puis celui de l'autre source,
# puis l'ancien dossier sans suffixe ; le premier qui satisfait `present`
# (`dir.exists` par defaut) est retenu. Rend `dossier` (le dossier retenu, ou
# celui de la source declaree quand aucun ne convient), `source` (celle du
# dossier retenu, NULL pour l'ancien dossier), `declaree`, `repli` (TRUE quand
# la source lue est connue et differe de la source declaree) et `candidats`
# (les dossiers dans l'ordre, nommes par leur source, `ancien` pour le dernier).
# En disposition par source, `dossier`, `source` et `repli` ne sont
# qu'indicatifs : les lecteurs du coeur refont eux-memes la recherche, et la
# source reellement lue vient de leurs attributs (`.source_lue()`). Seuls FAST
# (liste ici) et les candidats s'appuient sur ce choix.
.dossier_sante <- function(chemin, methode, disposition = .disposition_sante(chemin),
                           source = .source_s2_projet(chemin), present = dir.exists) {
  lay <- file.path(chemin, "cache", "layers")
  # `candidats$ancien` reste l'ancien chemin : c'est celui que recoivent les
  # lecteurs du coeur, qui trouvent eux-memes le rangement par methode.
  ancien <- file.path(lay, .DOSSIERS_SANTE[[methode]])
  deplace <- .dossier_methode(lay, methode)
  if (!identical(disposition, "par_source")) {
    return(list(dossier = if (isTRUE(present(deplace))) deplace else ancien,
                source = NULL, declaree = NULL, repli = FALSE,
                candidats = list(ancien = ancien)))
  }
  declaree <- source %||% unname(.SOURCE_DEFAUT_SANTE[[methode]])
  ordre <- c(declaree, setdiff(.SOURCES_S2, declaree))
  # Par source : le rangement par methode s'il est la, sinon le precedent.
  par_source <- vapply(ordre, function(src) {
    nouveau <- .dossier_methode(lay, methode, src)
    if (isTRUE(present(nouveau))) nouveau else paste0(ancien, "_", src)
  }, "")
  candidats <- c(as.list(par_source), list(ancien = ancien))
  essais <- c(as.list(par_source), list(deplace, ancien))
  retenu <- Find(function(d) isTRUE(present(d)), essais) %||% candidats[[declaree]]
  src <- .source_du_chemin(retenu, lay)
  list(dossier = retenu, source = src, declaree = declaree,
       repli = !is.null(src) && !identical(src, declaree), candidats = candidats)
}

# Source reellement lue par un lecteur du coeur : les attributs `source_s2` et
# `source_s2_repli` qu'il pose dans un projet range par source (NA : l'ancien
# dossier, source inconnue). Rend `source` (NULL si inconnue), `repli` (la
# source lue est connue et differe de la source declaree de `d` : recalcule
# ici, car le coeur le juge par rapport a la source qu'on lui a passee, qui
# n'est pas toujours la source declaree) et `dossier` : celui du chemin
# reellement lu quand `chemin` est donne, sinon celui de la source lue parmi
# les candidats de `d`, l'ancien dossier a defaut. Ancienne disposition :
# l'ancien dossier, sans source.
.source_lue <- function(x, d, disposition, chemin = NULL) {
  if (!identical(disposition, "par_source") || is.null(x)) {
    return(list(source = NULL, repli = FALSE, dossier = d$candidats$ancien))
  }
  s <- attr(x, "source_s2", exact = TRUE)
  s <- if (is.character(s) && length(s) == 1L && !is.na(s) && s %in% .SOURCES_S2) s else NULL
  s_dossier <- if (!is.null(chemin) && !is.na(chemin)) {
    .source_du_chemin(chemin, dirname(d$candidats$ancien))
  } else s
  list(source = s, repli = !is.null(s) && !identical(s, d$declaree),
       dossier = if (is.null(s_dossier)) d$candidats$ancien else d$candidats[[s_dossier]])
}

# Libelle de la source Sentinel-2 d'une couche (FR ou EN), ou NULL si la source
# est inconnue. Repli : quand le dossier lu n'est pas celui de la source
# declaree, "Theia (repli : Sen2Cor indisponible)" ; quand il l'est (FAST :
# fichier etiquete d'une autre source que son dossier), le libelle reste
# factuel : "Theia (source declaree : Sen2Cor)".
.libelle_source <- function(source, declaree, repli, tx, source_dossier = source) {
  if (is.null(source)) return(NULL)
  nom <- .NOMS_SOURCES_S2[[source]]
  if (!isTRUE(repli) || is.null(declaree)) return(nom)
  modele <- if (identical(source_dossier, declaree)) tx$source_ecart else tx$source_repli
  sprintf(modele, nom, .NOMS_SOURCES_S2[[declaree]])
}

# Champs de source d'une couche : `source_s2`, `source_s2_repli` (disposition
# par source seulement) et `source_s2_libelle` ; le libelle de la couche dit le
# repli. Ancienne disposition : aucun champ nouveau, libelle inchange.
.avec_source <- function(couche, source, declaree, repli, disposition, tx, source_dossier = source) {
  # `[<-` garde l'element meme NULL : `cc$source_s2` ne doit jamais retomber, par
  # correspondance partielle, sur `source_s2_repli`.
  couche["source_s2"] <- list(source)
  if (!identical(disposition, "par_source")) return(couche)
  couche$source_s2_repli <- isTRUE(repli)
  # Toujours present par source, `NULL` (JSON `null`) quand la source est inconnue.
  couche["source_s2_libelle"] <- list(.libelle_source(source, declaree, repli, tx, source_dossier))
  if (isTRUE(repli) && !is.null(couche$source_s2_libelle)) {
    couche$libelle <- paste(couche$libelle, couche$source_s2_libelle, sep = " \u00b7 ")
  }
  couche
}

# Tous les dossiers de la methode que la disposition peut porter (pour
# retrouver la zone de suivi quand `metadata.json` ne la donne pas).
.dossiers_sante_candidats <- function(chemin, disposition) {
  lay <- file.path(chemin, "cache", "layers")
  ancien <- file.path(lay, .DOSSIERS_SANTE)
  methodes <- names(.DOSSIERS_SANTE)
  deplaces <- vapply(methodes, .dossier_methode, "", lay = lay)
  if (!identical(disposition, "par_source")) return(c(ancien, deplaces))
  nouveaux <- unlist(lapply(.SOURCES_S2, function(src) vapply(methodes, .dossier_methode, "", lay = lay, source = src)))
  unname(c(ancien, paste0(ancien, "_sen2cor"), paste0(ancien, "_theia"), deplaces, nouveaux))
}

# Execute `expr` avec l'option `nemeton.dossiers_par_source` calee sur la
# disposition du projet, puis la remet comme elle etait (y compris absente).
.avec_disposition <- function(disposition, expr) {
  old <- options(nemeton.dossiers_par_source = identical(disposition, "par_source"))
  on.exit(options(old), add = TRUE)
  expr
}

# Rasters FORDEAD, FAST, RECONFORT et ICD d'un projet : zone de suivi tiree de
# metadata.json (`monitoring_zone_id`), comme dans l'application.
.zone_suivi <- function(chemin, disposition = .disposition_sante(chemin)) {
  meta <- tryCatch(jsonlite::read_json(file.path(chemin, "metadata.json")), error = function(e) list())
  z <- suppressWarnings(as.integer(meta$monitoring_zone_id %||% NA))
  if (!is.na(z)) return(z)
  # Repli : la zone dont un dossier de cache existe.
  d <- list.files(.dossiers_sante_candidats(chemin, disposition), pattern = "^zone_[0-9]+$")
  if (length(d)) as.integer(sub("^zone_", "", d[1])) else NA_integer_
}

#' Catalogue of the rasters cached in a project
#'
#' @param chemin Project folder.
#' @param langue `"fr"` or `"en"`.
#' @return list: `couches`, one entry per available layer (`id`, `theme`,
#'   `libelle`, `source`, `lire` (function returning a SpatRaster),
#'   `legende`, `date`, `frise` (function of a date, or NULL)), and
#'   `absentes`, the missing layer groups with the way to produce them.
#' @noRd
.catalogue_rasters <- function(chemin, langue = "fr") {
  tx <- .textes_rasters(langue)
  couches <- list()
  absentes <- list()
  ajouter <- function(x) couches[[x$id]] <<- x
  lay <- file.path(chemin, "cache", "layers")
  disp <- .disposition_sante(chemin)
  # La source n'est donnee au coeur que pour la disposition par source.
  src_projet <- if (identical(disp, "par_source")) .source_s2_projet(chemin)
  zone <- .zone_suivi(chemin, disp)
  d_fd <- .dossier_sante(chemin, "fordead", disp, src_projet)
  d_rc <- .dossier_sante(chemin, "reconfort", disp, src_projet)
  # FAST est liste ici (un masque par indice et par mode) : le dossier retenu
  # est le premier, dans l'ordre du coeur, qui porte des masques de la zone.
  motif_fast <- "^fast_alert_[A-Z]+_[a-z]+_.*\\.tif$"
  fichiers_fast <- function(d) {
    if (is.na(zone)) return(character())
    list.files(file.path(d, paste0("zone_", zone)), pattern = motif_fast, full.names = TRUE)
  }
  d_fa <- .dossier_sante(chemin, "fast", disp, src_projet,
                         present = function(d) length(fichiers_fast(d)) > 0L)

  # Les lecteurs du coeur recoivent l'ancien dossier et la source du projet :
  # dans un projet range par source, ils suivent eux-memes l'ordre de lecture
  # (source declaree, autre source, ancien dossier) et disent la source lue
  # (attributs `source_s2`, `source_s2_repli`). Aucun precontrole ici.

  # FORDEAD : masque de severite 0-4 (classe 0 transparente) et date de
  # premiere anomalie ; la frise montre la severite des pixels detectes
  # avant chaque date (meme filtrage cumulatif que l'application).
  cd <- d_fd$candidats$ancien
  sev <- if (!is.na(zone)) tryCatch(.avec_disposition(disp,
    nemeton::read_fordead_dieback_mask(NULL, zone_id = zone, cache_dir = cd, source_s2 = src_projet)),
    error = function(e) NULL)
  if (!is.null(sev)) {
    lu_fd <- .source_lue(sev, d_fd, disp)
    # La date de premiere anomalie est cherchee d'abord dans la source du masque.
    fa <- tryCatch(.avec_disposition(disp,
      nemeton::read_fordead_layer(NULL, zone_id = zone, layer = "first_anomaly", cache_dir = cd,
                                  source_s2 = lu_fd$source %||% src_projet)),
      error = function(e) NULL)
    # Le coeur peut la trouver ailleurs que le masque (autre source, ancien
    # dossier) : une date d'une autre source ne s'applique pas a ce masque, ni
    # en couche ni en frise. On ne la sert pas.
    lu_fa <- .source_lue(fa, d_fd, disp)
    if (!identical(lu_fa$source, lu_fd$source)) fa <- NULL
    leg <- .legende_classes(0:4, tx$sev, .COULEURS_SEVERITE, transparentes = 0)
    src_fd <- list.files(file.path(lu_fd$dossier, paste0("zone_", zone)), recursive = TRUE, full.names = TRUE)
    ajouter(.avec_source(list(id = "fordead_severite", theme = "sante", libelle = tx$fordead_severite,
                 source = "FORDEAD (nemeton, Sentinel-2)", lire = function() sev, legende = leg,
                 sources = src_fd,
                 premiere = fa,
                 frise = if (!is.null(fa)) function(date) {
                   jours <- as.numeric(as.Date(date))
                   terra::ifel(fa <= jours, sev, NA)
                 }), lu_fd$source, d_fd$declaree, lu_fd$repli, disp, tx))
    if (!is.null(fa)) {
      rng <- range(terra::values(fa, mat = FALSE), na.rm = TRUE)
      if (all(is.finite(rng))) {
        ajouter(.avec_source(list(id = "fordead_premiere_anomalie", theme = "sante", libelle = tx$fordead_premiere,
                     source = "FORDEAD (nemeton, Sentinel-2)", lire = function() fa, sources = src_fd,
                     legende = .legende_continue(rng[1], rng[2], "RdYlBu", inverser = TRUE, format = "date")),
                     lu_fa$source, d_fd$declaree, lu_fa$repli, disp, tx))
      }
    }
  } else absentes$fordead <- tx$absente$fordead

  # FAST : masques d'alerte en quartiles 1-4, un par indice et par mode ; le
  # plus recent de chaque. Par source, l'etiquette de chaque masque vient du
  # lecteur du coeur : le tag `source_s2` du fichier prime sur son dossier.
  fast <- fichiers_fast(d_fa$dossier)
  if (length(fast)) {
    fast <- fast[order(file.mtime(fast), decreasing = TRUE)]
    cle <- sub("^fast_alert_([A-Z]+)_([a-z]+)_.*$", "\\1|\\2", basename(fast))
    for (i in which(!duplicated(cle))) {
      p <- strsplit(cle[i], "|", fixed = TRUE)[[1]]
      f <- fast[i]
      src_fa <- d_fa$source
      repli_fa <- d_fa$repli
      if (identical(disp, "par_source")) {
        m <- tryCatch(.avec_disposition(disp, nemeton::read_fast_alert_mask(
          NULL, zone_id = zone, run_id = sub("^fast_alert_(.*)\\.tif$", "\\1", basename(f)),
          cache_dir = d_fa$candidats$ancien, apply_zone_mask = FALSE, source_s2 = src_projet)),
          error = function(e) NULL)
        if (!is.null(m)) {
          lu_m <- .source_lue(m, d_fa, disp)
          src_fa <- lu_m$source %||% d_fa$source
          repli_fa <- lu_m$repli
        }
      }
      ajouter(.avec_source(list(id = tolower(paste("fast", p[1], p[2], sep = "_")), theme = "sante",
                   libelle = sprintf(tx$fast, p[1], p[2]), source = "FAST (nemeton, Sentinel-2)",
                   lire = local({ f <- f; function() terra::rast(f) }), sources = f,
                   legende = .legende_classes(0:4, c(tx$sev[1], tx$fast_cl), c(NA, .COULEURS_FAST), transparentes = 0),
                   date = format(file.mtime(f), "%Y-%m-%d")),
                   src_fa, d_fa$declaree, repli_fa, disp, tx, source_dossier = d_fa$source))
    }
  } else absentes$fast <- tx$absente$fast

  # RECONFORT : couches et palettes du manifeste du coeur. Le coeur choisit
  # lui-meme la racine (`reconfort_<source>`, l'autre source, l'ancien
  # dossier) : on lui donne l'ancien chemin et la source du projet.
  rc <- d_rc$candidats$ancien
  man <- if (!is.na(zone)) tryCatch(.avec_disposition(disp,
    nemeton::reconfort_cache_manifest(rc, zone_id = zone, source_s2 = src_projet)),
    error = function(e) NULL)
  n_rec <- 0L
  if (is.data.frame(man) && nrow(man)) {
    # Chemins du manifeste (absolus en pratique ; relatifs, cherches d'abord
    # sous le dossier de la source lue). Le dossier dit est celui du chemin
    # reellement lu, pas celui que suggere l'etiquette.
    cands <- unique(c(.source_lue(man, d_rc, disp)$dossier, unlist(d_rc$candidats, use.names = FALSE)))
    resoudre <- function(p) Filter(file.exists, c(file.path(lay, p), p, file.path(cands, p)))[1]
    chemins <- vapply(as.character(man$path), resoudre, "", USE.NAMES = FALSE)
    lu_rc <- .source_lue(man, d_rc, disp, chemin = chemins[!is.na(chemins)][1])
    for (i in seq_len(nrow(man))) {
      m <- man[i, ]
      f <- chemins[i]
      if (is.na(f) || !nzchar(f %||% "")) next
      annee <- regmatches(m$path, regexpr("(19|20)[0-9]{2}(?=[^0-9]*\\.tif$)", m$path, perl = TRUE))
      leg <- if (isTRUE(m$categorical)) {
        .legende_classes(1:3, tx$rec_cl, .COULEURS_RECONFORT, concernees = 2:3)
      } else {
        .legende_continue(m$vmin, m$vmax, if (is.na(m$palette)) "viridis" else m$palette,
                          inverser = isTRUE(m$reverse))
      }
      id <- switch(m$role, score = "reconfort_score", classification = "reconfort_classes",
                   probability = "reconfort_proba", paste0("reconfort_", m$id))
      ajouter(.avec_source(list(id = id, theme = "sante",
                   libelle = tx[[id]] %||% id, source = "RECONFORT (nemeton, DSF)",
                   lire = local({ f <- f; function() terra::rast(f)[[1]] }), sources = f,
                   legende = leg, date = if (length(annee)) annee else NULL),
                   lu_rc$source, d_rc$declaree, lu_rc$repli, disp, tx))
      n_rec <- n_rec + 1L
    }
  }
  if (!n_rec) absentes$reconfort <- tx$absente$reconfort

  icd <- tryCatch(.couche_icd(chemin, zone, disp, src_projet, tx), error = function(e) e)
  if (inherits(icd, "error")) {
    absentes$icd <- paste0(tx$icd, " : ", .raison(icd))
  } else if (is.null(icd)) {
    absentes$icd <- tx$absente$icd
  } else ajouter(icd)

  # Accessibilite : rasters categoriels a niveaux (terra), une couche par
  # moteur, plus les classes de distance de debardage.
  acc <- file.path(chemin, "cache", "accessibility")
  n_acc <- 0L
  illisibles <- 0L
  for (id in c("acc_skidder", "acc_porteur", "acc_camion_dfci", "acc_classes_debardage")) {
    f <- file.path(acc, paste0(id, ".tif"))
    if (!file.exists(f)) next
    # La legende lit les valeurs : un fichier abime echoue ici, pas au rendu.
    leg <- tryCatch({ r <- terra::rast(f); .legende_niveaux(r, tx) }, error = function(e) e)
    if (inherits(leg, "error")) {
      absentes[[id]] <- paste0(tx[[id]], " : ", .raison(leg))
      illisibles <- illisibles + 1L
      next
    }
    ajouter(list(id = id, theme = "accessibilite", libelle = tx[[id]],
                 source = "foretaccess (nemetonshiny)",
                 lire = local({ f <- f; function() terra::rast(f) }), legende = leg, sources = f,
                 date = format(file.mtime(f), "%Y-%m-%d")))
    n_acc <- n_acc + 1L
  }
  if (!n_acc && !illisibles) absentes$accessibilite <- tx$absente$accessibilite

  # Regeneration : carte climatique bivariee (classe 1-100, palette 10 x 10
  # et bornes donnees par le .meta.json du coeur), une par source.
  cl <- list.files(file.path(chemin, "cache", "regeneration", "climat"),
                   pattern = "^carte_[a-z0-9]+_.*[^s]\\.tif$", full.names = TRUE)
  cl <- cl[!grepl("_tendances\\.tif$", cl)]
  for (f in cl) {
    meta <- tryCatch(jsonlite::read_json(sub("\\.tif$", ".meta.json", f), simplifyVector = TRUE),
                     error = function(e) NULL)
    if (is.null(meta$palette$colors) || !identical(meta$status %||% "ok", "ok")) next
    src <- toupper(sub("^carte_([a-z0-9]+)_.*$", "\\1", basename(f)))
    n <- as.integer(round(sqrt(length(meta$palette$colors))))
    ajouter(list(
      id = tolower(paste0("climat_", src)), theme = "regeneration",
      libelle = sprintf(tx$climat, src), source = paste(src, "(nemeton, r\u00e9g\u00e9n\u00e9ration)"),
      lire = local({ f <- f; function() terra::rast(f)[[1]] }),
      sources = c(f, sub("\\.tif$", ".meta.json", f)),
      legende = list(type = "bivarie", n = n,
                     classes = lapply(seq_along(meta$palette$colors), function(i) {
                       list(valeur = meta$palette$classes[i], couleur = meta$palette$colors[i])
                     }),
                     # classe = (rang Tmax - 1) * n + rang precipitations
                     # (nemeton, .climat_classer) : Tmax en ordonnee.
                     axe_x = list(nom = "\u0394P", unite = "mm", bornes = meta$bornes$precip),
                     axe_y = list(nom = "\u0394T\u00b0max", unite = "\u00b0C", bornes = meta$bornes$tmax)),
      date = if (length(meta$periode)) paste(meta$periode, collapse = "\u2013")))
  }
  regen <- file.path(chemin, "cache", "regeneration", "sensibilite.gpkg")
  if (!length(cl) && !file.exists(regen)) absentes$regeneration <- tx$absente$regeneration

  list(couches = couches, absentes = absentes, zone = zone)
}

# Message d'une erreur sans chemin local (le manifeste part dans la vue mise en
# ligne) : de chaque chemin, seul le nom du fichier reste.
.raison <- function(e) {
  gsub("(?<![[:alnum:]_.])(?:~|[A-Za-z]:)?[/\\\\](?:(?:(?!\\.[A-Za-z0-9]{1,8}[ ,;)])[^/\\\\'\"\n:])+[/\\\\])*", "",
       iconv(conditionMessage(e), "UTF-8", "UTF-8", sub = "?"), perl = TRUE)
}

# ICD (indice de decoloration) : lu comme l'application (dossier `annuel` de la
# zone, lecteur du coeur, memes couleurs et libelles), une image par annee.
.COULEURS_ICD <- c("#ffffb2", "#fecc5c", "#fd8d3c", "#e31a1c", "#800026")

# Les poids du projet different-ils de ceux du dernier calcul ? Meme regle que
# l'application ; sans temoin ou sans poids lisibles : non.
.icd_poids_obsoletes <- function(temoin, metadata) {
  if (is.null(temoin$poids)) return(FALSE)
  def <- nemeton::icd_poids_defaut()
  idx <- setdiff(names(def), c("essence", "mois_debut", "mois_fin"))
  poids <- def[, c("essence", idx), drop = FALSE]
  cfg <- metadata$icd_poids$poids
  for (i in seq_len(nrow(poids))) for (k in idx) {
    v <- suppressWarnings(as.numeric(cfg[[poids$essence[i]]][[k]] %||% NA))
    if (length(v) == 1L && is.finite(v) && v >= 0) poids[i, k] <- v
  }
  valide <- tryCatch(suppressMessages(nemeton::icd_poids_valider(poids)), error = function(e) NULL)
  if (is.null(valide)) return(FALSE)
  for (i in seq_len(nrow(valide))) {
    ligne <- temoin$poids[[as.character(valide$essence[i])]]
    if (is.null(ligne)) return(TRUE)
    for (k in idx) {
      a <- suppressWarnings(as.numeric(ligne[[k]] %||% NA))
      if (length(a) != 1L || is.na(a) || abs(a - valide[i, k]) > 1e-6) return(TRUE)
    }
  }
  FALSE
}

# Couche ICD du catalogue, NULL sans resultat ; erreur si aucune annee ne se lit.
.couche_icd <- function(chemin, zone, disp, src_projet, tx) {
  if (is.na(zone)) return(NULL)
  annuel <- function(d) file.path(d, paste0("zone_", zone), "annuel")
  d <- .dossier_sante(chemin, "icd", disp, src_projet,
                      present = function(x) length(list.files(annuel(x), "^[0-9]{4}\\.tif$")) > 0L)
  fichiers <- list.files(annuel(d$dossier), "^[0-9]{4}\\.tif$", full.names = TRUE)
  if (!length(fichiers)) return(NULL)
  lire_json <- function(f) tryCatch(suppressWarnings(jsonlite::read_json(f)), error = function(e) NULL)
  zdir <- file.path(d$dossier, paste0("zone_", zone))
  temoin <- lire_json(file.path(zdir, "app_icd.json"))
  annees <- sub("\\.tif$", "", basename(fichiers))
  if (length(temoin$annees)) annees <- intersect(annees, as.character(unlist(temoin$annees)))
  annees <- sort(annees)
  lire_an <- function(an) {
    r <- .avec_disposition(disp, nemeton::read_icd_raster(zone, as.integer(an), d$dossier, layer = "niveau"))
    if (is.null(r)) .abort("Niveaux de l'ICD absents pour {an}.", "nemetonmcp_icd_incomplet")
    r
  }
  essais <- lapply(stats::setNames(annees, annees), function(an) {
    # Un bloc abime au milieu du fichier ne fait qu'avertir : annee illisible.
    tryCatch({ r <- lire_an(an); terra::values(r, mat = FALSE); r }, error = function(e) e,
             warning = function(w) simpleError(conditionMessage(w)))
  })
  mauvaises <- vapply(essais, inherits, logical(1), "error")
  if (length(annees) && all(mauvaises)) stop(essais[[length(essais)]])
  bonnes <- annees[!mauvaises]
  if (!length(bonnes)) return(NULL)
  provisoire <- as.character(temoin$annee_provisoire %||% lire_json(file.path(zdir, "meta.json"))$annee_provisoire)
  libelle_an <- function(an) if (an %in% provisoire) paste0(an, " (", tx$provisoire, ")") else an
  notes <- c(
    if (.icd_poids_obsoletes(temoin, lire_json(file.path(chemin, "metadata.json")))) tx$icd_poids,
    if (isFALSE(temoin$coupes_retirees)) tx$icd_coupes,
    if (any(mauvaises)) sprintf(tx$icd_illisibles, paste(annees[mauvaises], collapse = ", ")))
  couche <- list(id = "icd", theme = "sante", libelle = tx$icd,
                 source = "ICD (nemeton, Sentinel-2)", date = NULL,
                 lire = function() essais[[bonnes[length(bonnes)]]],
                 # Concernee : en alerte (niveau 2, seuil -2 du coeur) ou au-dela.
                 legende = .legende_classes(0:4, tx$icd_niv, .COULEURS_ICD, concernees = 2:4),
                 sources = c(fichiers, file.path(zdir, c("app_icd.json", "meta.json"))),
                 frise = function(an) {
                   if (!an %in% bonnes) .abort("Annee {an} absente de l'ICD.", "nemetonmcp_couche_absente")
                   essais[[an]]
                 },
                 dates_frise = bonnes, libelle_date = libelle_an, frise_titre = tx$annee,
                 note = if (length(notes)) paste(notes, collapse = " "))
  src <- .source_du_chemin(d$dossier, file.path(chemin, "cache", "layers"))
  # La source des images est ecrite a cote de l'ICD.
  lue <- src %||% lire_json(file.path(zdir, "meta.json"))$source_s2
  if (is.character(lue) && length(lue) == 1L && lue %in% names(.NOMS_SOURCES_S2)) {
    couche$source <- paste0("ICD (nemeton, Sentinel-2 \u00b7 ", .NOMS_SOURCES_S2[[lue]], ")")
  }
  .avec_source(couche, src, d$declaree, !is.null(src) && !is.null(d$declaree) && src != d$declaree, disp, tx)
}

# Legende d'un raster categoriel a niveaux (accessibilite) : libelles connus
# traduits, couleurs de l'application, « hors foret » transparent.
.legende_niveaux <- function(r, tx) {
  lv <- tryCatch(terra::levels(r)[[1]], error = function(e) NULL)
  if (!is.data.frame(lv) || !nrow(lv)) {
    v <- sort(unique(stats::na.omit(terra::values(r, mat = FALSE))))
    lv <- data.frame(value = v, classe = as.character(v))
  }
  codes <- as.numeric(lv[[1]])
  noms <- as.character(lv[[2]])
  ct <- tryCatch(terra::coltab(r)[[1]], error = function(e) NULL)
  cols <- rep(NA_character_, length(codes))
  if (is.data.frame(ct) && nrow(ct)) {
    j <- match(codes, ct[[1]])
    hex <- ifelse(is.na(j), NA, grDevices::rgb(ct$red[j], ct$green[j], ct$blue[j], maxColorValue = 255))
    if (length(unique(stats::na.omit(hex))) > 1L) cols <- hex
  }
  connues <- is.na(cols) & noms %in% names(.COULEURS_ACC)
  cols[connues] <- .COULEURS_ACC[noms[connues]]
  manque <- which(is.na(cols))
  cols[manque] <- .COULEURS_REPLI[((seq_along(manque) - 1L) %% length(.COULEURS_REPLI)) + 1L]
  libelles <- ifelse(noms %in% names(tx$acc), tx$acc[noms],
                     ifelse(grepl("^[0-9]+-[0-9]+$", noms), paste(sub("-", "\u2013", noms), "m"),
                            ifelse(grepl("^> ?[0-9]+$", noms), paste(noms, "m"), noms)))
  .legende_classes(codes, unname(libelles), cols, transparentes = codes[noms == "hors_foret"])
}

#' Render a raster as a georeferenced PNG for Leaflet
#'
#' @param r SpatRaster (first layer used).
#' @param legende Legend of the layer (`.colorer()`).
#' @param fichier PNG to write.
#' @param max_px Largest side of the image, in pixels.
#' @param ugs Management units (sf) or NULL. When given, pixels farther than
#'   `marge_m` from every unit are greyed (luminance) at `.OPACITE_CONTEXTE`.
#' @param marge_m Margin around the units, in metres.
#' @return list: `emprise` `[[sud, ouest], [nord, est]]` (WGS84, the
#'   `L.imageOverlay` bounds), `largeur`, `hauteur`, `taille_octets`.
#' @noRd
.rendre_png <- function(r, legende, fichier, max_px = .RASTER_MAX_PX, ugs = NULL, marge_m = .MARGE_UG_M) {
  r <- r[[1]]
  if (terra::is.factor(r)) r <- terra::as.int(r)
  continu <- identical(legende$type, "continu")
  facteur <- ceiling(max(dim(r)[1:2]) / max_px)
  if (facteur > 1) r <- terra::aggregate(r, facteur, fun = if (continu) "mean" else "modal", na.rm = TRUE)
  m <- terra::project(r, "EPSG:3857", method = if (continu) "bilinear" else "near")
  coul <- .colorer(terra::values(m, mat = FALSE), legende)
  nr <- terra::nrow(m)
  nc <- terra::ncol(m)
  rgb <- grDevices::col2rgb(ifelse(is.na(coul), "#000000", coul)) / 255
  alpha <- ifelse(is.na(coul), 0, 1)
  dedans <- .masque_ugs(m, ugs, marge_m)
  if (!is.null(dedans)) {
    hors <- !dedans & !is.na(coul)
    gris <- 0.299 * rgb[1, hors] + 0.587 * rgb[2, hors] + 0.114 * rgb[3, hors]
    for (k in 1:3) rgb[k, hors] <- gris
    alpha[hors] <- .OPACITE_CONTEXTE
  }
  img <- array(0, dim = c(nr, nc, 4))
  # terra rend les valeurs ligne par ligne, du nord au sud : l'ordre d'une image.
  for (k in 1:3) img[, , k] <- matrix(rgb[k, ], nrow = nr, ncol = nc, byrow = TRUE)
  img[, , 4] <- matrix(alpha, nrow = nr, ncol = nc, byrow = TRUE)
  dir.create(dirname(fichier), recursive = TRUE, showWarnings = FALSE)
  png::writePNG(img, fichier)
  e <- as.vector(terra::ext(m))
  coins <- sf::st_transform(sf::st_sfc(sf::st_point(c(e[["xmin"]], e[["ymin"]])),
                                       sf::st_point(c(e[["xmax"]], e[["ymax"]])), crs = 3857), 4326)
  xy <- round(sf::st_coordinates(coins), 6)
  list(emprise = list(c(xy[1, 2], xy[1, 1]), c(xy[2, 2], xy[2, 1])),
       largeur = nc, hauteur = nr, taille_octets = .taille(fichier))
}

# Pixels de la grille `m` (EPSG:3857) a moins de `marge_m` d'une unite de
# gestion : vecteur logique dans l'ordre de terra::values(), ou NULL sans UG.
# La marge est prise en metres vrais (projection locale), pas en
# metres Web Mercator, qui s'etirent avec la latitude.
.masque_ugs <- function(m, ugs, marge_m = .MARGE_UG_M) {
  if (is.null(ugs) || !inherits(ugs, "sf") || !nrow(ugs)) return(NULL)
  g <- sf::st_geometry(ugs)
  g <- g[!sf::st_is_empty(g)]
  if (!length(g)) return(NULL)
  g <- sf::st_transform(g, 4326)
  # Projection en metres centree sur les unites : la marge reste en metres vrais
  # meme quand s2 est coupe (un tampon en degres sortirait du globe).
  b <- sf::st_bbox(g)
  metrique <- sprintf("+proj=aeqd +lat_0=%.6f +lon_0=%.6f +datum=WGS84 +units=m",
                      (b[["ymin"]] + b[["ymax"]]) / 2, (b[["xmin"]] + b[["xmax"]]) / 2)
  g <- sf::st_make_valid(sf::st_transform(g, metrique))
  if (marge_m > 0) g <- sf::st_buffer(g, marge_m)
  g <- sf::st_transform(sf::st_union(g), 3857)
  z <- terra::rasterize(terra::vect(g), m[[1]], field = 1, touches = TRUE)
  !is.na(terra::values(z, mat = FALSE))
}

#' Dates of a timeline (pure function, tested)
#'
#' @param jours Range of dates, in days since 1970.
#' @return Character vector of ISO dates: month ends over two years or less,
#'   year ends beyond, always ending on the last date; at most `.FRISE_MAX`.
#' @noRd
.dates_frise <- function(jours, max_n = .FRISE_MAX) {
  jours <- jours[is.finite(jours)]
  if (!length(jours)) return(character())
  d <- as.Date(range(jours), origin = "1970-01-01")
  mensuel <- as.numeric(d[2] - d[1]) <= 731
  debut <- as.Date(format(d[1], if (mensuel) "%Y-%m-01" else "%Y-01-01"))
  pas <- seq(debut, d[2], by = if (mensuel) "month" else "year")
  fins <- vapply(pas, function(x) {
    s <- seq(x, by = if (mensuel) "month" else "year", length.out = 2)[2] - 1
    as.character(min(s, d[2]))
  }, "")
  fins <- unique(c(fins, as.character(d[2])))
  if (length(fins) > max_n) fins <- unique(c(fins[round(seq(1, length(fins), length.out = max_n))], as.character(d[2])))
  fins
}

# Statistiques d'une couche par unite de gestion : part de surface par
# classe (couches a classes), ou moyenne, min et max (continues).
.stats_ug <- function(r, legende, ugs) {
  if (is.null(ugs) || !nrow(ugs)) return(NULL)
  r <- r[[1]]
  if (terra::is.factor(r)) r <- terra::as.int(r)
  v <- tryCatch(terra::extract(r, terra::vect(sf::st_transform(ugs, terra::crs(r))), ID = TRUE),
                error = function(e) NULL)
  if (is.null(v) || !nrow(v)) return(NULL)
  surf_px <- prod(terra::res(r)) / 1e4
  ids <- as.character(ugs$ug_id)
  out <- lapply(split(v[[2]], factor(v$ID, levels = seq_along(ids))), function(x) {
    x <- x[!is.na(x)]
    if (!length(x)) return(NULL)
    if (identical(legende$type, "continu")) {
      return(list(moyenne = signif(mean(x), 4), min = signif(min(x), 4), max = signif(max(x), 4),
                  n_px = length(x)))
    }
    t <- table(x)
    list(parts = as.list(stats::setNames(round(as.numeric(t) / length(x), 4), names(t))),
         surface_ha = round(length(x) * surf_px, 2))
  })
  stats::setNames(out, ids)[!vapply(out, is.null, TRUE)]
}

# Serie de la frise par unite : surface (ha) touchee (classe >= 1) a chaque
# date, a partir de la severite et de la date de premiere anomalie.
.serie_frise_ug <- function(sev, fa, dates, ugs) {
  if (is.null(ugs) || !nrow(ugs) || !length(dates)) return(NULL)
  v <- tryCatch(terra::extract(c(sev[[1]], fa[[1]]), terra::vect(sf::st_transform(ugs, terra::crs(sev))), ID = TRUE),
                error = function(e) NULL)
  if (is.null(v)) return(NULL)
  surf_px <- prod(terra::res(sev)) / 1e4
  jours <- as.numeric(as.Date(dates))
  ids <- as.character(ugs$ug_id)
  touches <- !is.na(v[[2]]) & v[[2]] >= 1 & !is.na(v[[3]])
  out <- lapply(seq_along(ids), function(i) {
    x <- v[[3]][v$ID == i & touches]
    round(vapply(jours, function(j) sum(x <= j) * surf_px, 0), 2)
  })
  stats::setNames(out, ids)
}

# UGF d'un projet (sf, une ligne par UGF : ug_id, label, cadastral_refs) sans
# charger les indicateurs, ou NULL. Lit les fichiers d'UGF du projet
# (data/tenements.gpkg, data/ugs.json) sans rien ecrire, puis ug_build_sf()
# (quelques secondes : unions de geometries), garde en memoire tant que ces
# deux fichiers ne changent pas.
.ug_sf_leger <- function(id, chemin = .ns("get_project_path")(id)) {
  tryCatch({
    d <- file.path(chemin, "data")
    fichiers <- file.path(d, c("tenements.gpkg", "ugs.json"))
    if (!all(file.exists(fichiers))) return(NULL)
    cle <- paste("ugf", id, .cle_fichiers(fichiers), sep = "|")
    if (!is.null(.cache_lecture[[cle]])) return(.cache_lecture[[cle]])
    ugs <- jsonlite::read_json(file.path(d, "ugs.json"), simplifyVector = TRUE)
    if (!is.data.frame(ugs)) ugs <- as.data.frame(ugs, stringsAsFactors = FALSE)
    p <- list(id = id, path = chemin, parcels = .ns("load_parcels")(id),
              tenements = sf::st_read(file.path(d, "tenements.gpkg"), quiet = TRUE), ugs = ugs)
    if (!nrow(p$tenements) || !nrow(p$ugs)) return(NULL)
    g <- .ns("ug_build_sf")(p)
    if (!inherits(g, "sf") || !nrow(g)) return(NULL)
    for (k in grep(paste0("^ugf\\|", id, "\\|"), ls(.cache_lecture), value = TRUE)) rm(list = k, envir = .cache_lecture)
    .cache_lecture[[cle]] <- g
    g
  }, error = function(e) NULL)
}

# Unites de gestion du projet, en WGS84 simplifie, avec les variables de la
# regeneration (sensibilite.gpkg de nemetonshiny) quand elles existent.
.ugs_rasters <- function(id, chemin, langue) {
  # Les UGF lues directement (parcelles + tenements.gpkg + ugs.json) : pas
  # besoin de projet_lire(), qui reconstruit tout le projet (une quinzaine de
  # secondes sur Couchey), et juste aussi quand les indicateurs sont perimes.
  g <- .ug_sf_leger(id, chemin)
  if (is.null(g)) {
    lu <- tryCatch(.lire_projet(id, langue), error = function(e) NULL)
    g <- lu$familles %||% lu$indicateurs
  }
  if (is.null(g) || !inherits(g, "sf")) {
    g <- tryCatch(.ns("load_parcels")(id), error = function(e) NULL)
    if (is.null(g)) return(NULL)
    if (!"ug_id" %in% names(g)) g$ug_id <- as.character(g$id %||% seq_len(nrow(g)))
  }
  refs <- if ("cadastral_refs" %in% names(g)) g$cadastral_refs
  idt <- .identites_ug(as.character(g$ug_id), g$label %||% rep(NA_character_, nrow(g)), refs)
  x <- sf::st_sf(ug_id = as.character(g$ug_id), label = idt$label, parcelles = idt$parcelles,
                 surface_ha = round(as.numeric(sf::st_area(sf::st_transform(g, 2154))) / 1e4, 2),
                 geometry = sf::st_geometry(g))
  f <- file.path(chemin, "cache", "regeneration", "sensibilite.gpkg")
  if (file.exists(f)) {
    s <- tryCatch(sf::st_drop_geometry(sf::st_read(f, quiet = TRUE)), error = function(e) NULL)
    vars <- intersect(names(.TEXTES_RASTERS$fr$regen_var), names(s))
    if (length(vars) && "ug_id" %in% names(s)) {
      j <- match(x$ug_id, as.character(s$ug_id))
      for (v in vars) x[[paste0("regen_", v)]] <- signif(suppressWarnings(as.numeric(s[[v]][j])), 4)
    }
  }
  x
}

# Empreinte d'un ensemble de fichiers (date de modification la plus recente
# et nombre) : change des que l'un d'eux est recalcule.
.cle_fichiers <- function(fichiers) {
  fichiers <- fichiers[file.exists(fichiers)]
  if (!length(fichiers)) return("0")
  paste(format(max(as.numeric(file.mtime(fichiers))), digits = 15), length(fichiers), sep = ":")
}

# Entree du manifeste d'une couche, sans les fonctions de lecture. Les champs
# `source_s2_repli` et `source_s2_libelle` n'existent qu'en disposition par
# source : l'ancienne disposition garde exactement ses entrees.
.entree_couche <- function(cc, rendu, image, extra = list()) {
  # Par source (`source_s2_repli` pose), les deux champs sont toujours la,
  # `source_s2_libelle` a `null` quand la source est inconnue.
  repli <- if ("source_s2_repli" %in% names(cc)) {
    list(source_s2_repli = cc$source_s2_repli, source_s2_libelle = cc[["source_s2_libelle"]])
  } else list()
  c(list(id = cc$id, theme = cc$theme, libelle = cc$libelle, source = cc$source,
         date = cc$date, source_s2 = cc$source_s2), repli,
    Filter(Negate(is.null), list(note = cc$note, frise_titre = cc$frise_titre)),
    list(legende = cc$legende, image = image,
         emprise = rendu$emprise, largeur = rendu$largeur, hauteur = rendu$hauteur), extra)
}

#' Data of the raster views (forest health, accessibility, regeneration)
#'
#' Renders the rasters nemetonshiny cached in a project as georeferenced PNG
#' images (Web Mercator, with their WGS84 bounds for `L.imageOverlay`):
#' FORDEAD, FAST, RECONFORT and ICD (forest health), harvesting accessibility, and
#' the regeneration climate map. Nothing is recomputed.
#'
#' @param projet Project id or name.
#' @param couche `NULL` for the whole bundle (manifest `rasters.json`, unit
#'   outlines `ugs.geojson` and every image, to join to the artifact), or a
#'   layer id from that manifest to render only this layer.
#' @param date With `couche = "fordead_severite"`: show only the pixels first
#'   detected on or before this date (`"YYYY-MM-DD"`).
#' @param langue `"fr"` or `"en"`.
#' @param inclure_png Also return the image inline, base64 encoded
#'   (`png_base64`), for a view calling the connector (one layer only).
#' @param max_px Largest side of an image, in pixels.
#' @param theme Theme the view opens on: `"sante"`, `"accessibilite"` or
#'   `"regeneration"` (bundle only; default: the first with a layer).
#' @return JSON. Bundle: `fichiers` (`manifeste`, `ugs`, `images`, all to
#'   join to the artifact under `rasters/` for images), `couches` (id, theme,
#'   label), `absentes` (missing groups, with how to produce them; failed
#'   layers by id, and `unites`, with the reason). One
#'   layer: its manifest entry, `fichier`, and `png_base64` on demand.
#' @export
vue_rasters <- function(projet, couche = NULL, date = NULL, langue = "fr",
                        inclure_png = FALSE, max_px = .RASTER_MAX_PX, theme = NULL) {
  .mcp_call(langue = langue, {
    if (!requireNamespace("png", quietly = TRUE)) {
      .abort("Le paquet {.pkg png} est requis pour rendre les rasters.", "nemetonmcp_dependance_manquante")
    }
    id <- .resoudre_projet(projet)
    langue <- if (identical(langue, "en")) "en" else "fr"
    chemin <- .ns("get_project_path")(id)
    cat_r <- .catalogue_rasters(chemin, langue)
    dossier <- .dossier_vues("projets", id)
    dossier_img <- .dossier_vues("projets", id, "rasters")
    max_px <- as.integer(max_px %||% .RASTER_MAX_PX)

    if (!is.null(couche) && nzchar(couche)) {
      cc <- cat_r$couches[[couche]]
      if (is.null(cc)) {
        .abort(c("Couche {.val {couche}} absente du projet {.val {id}}.",
                 i = "Couches disponibles : {.val {names(cat_r$couches)}}."),
               "nemetonmcp_couche_absente", candidats = names(cat_r$couches))
      }
      r <- cc$lire()
      nom <- cc$id
      if (!is.null(date) && nzchar(date)) {
        if (is.null(cc$frise)) .abort("La couche {.val {couche}} n'a pas de frise temporelle.", "nemetonmcp_couche_absente")
        r <- cc$frise(date)
        nom <- paste0(cc$id, "_", gsub("-", "", date))
      }
      fichier <- file.path(dossier_img, paste0(nom, ".png"))
      ugs <- tryCatch(.ugs_rasters(id, chemin, langue), error = function(e) NULL)
      rendu <- .rendre_png(r, cc$legende, fichier, max_px, ugs = ugs)
      entree <- .entree_couche(cc, rendu, paste0("rasters/", basename(fichier)), list(date_frise = date))
      c(list(projet = id), entree, list(
        fichier = normalizePath(fichier), taille_octets = rendu$taille_octets,
        png_base64 = if (isTRUE(inclure_png))
          openssl::base64_encode(readBin(fichier, "raw", rendu$taille_octets), linebreaks = FALSE)))
    } else {
      theme <- if (!is.null(theme) && theme %in% c("sante", "accessibilite", "regeneration")) theme
      .paquet_rasters(id, chemin, cat_r, dossier, dossier_img, langue, max_px, theme)
    }
  })
}

# Cle du cache d'une couche : change avec ses fichiers, les unites, les reglages
# et la source Sentinel-2 reellement lue (repli compris) : un repli puis le
# retour de la source declaree ne ressert pas une vignette perimee.
.cle_couche <- function(cc, cle_ug, max_px, langue) {
  paste(.FORMAT_RASTERS, .cle_fichiers(cc$sources), cle_ug, max_px, langue,
        cc$source_s2 %||% "", if (isTRUE(cc$source_s2_repli)) "repli" else "",
        cc$source_s2_libelle %||% "", cc$note %||% "",
        as.character(utils::packageVersion("nemetonmcp")), sep = "|")
}

# Paquet complet de vue_rasters (voir sa documentation).
.paquet_rasters <- function(id, chemin, cat_r, dossier, dossier_img, langue, max_px, theme = NULL) {
  # Paquet complet : manifeste, unites de gestion et toutes les images. Une
  # couche dont les sources, les unites et les reglages n'ont pas change
  # reprend son entree et ses images du manifeste precedent (cle `cle`).
  fichier_man <- file.path(dossier, "rasters.json")
  avant <- tryCatch(jsonlite::read_json(fichier_man), error = function(e) NULL)
  # Premier rendu : ni manifeste ni couches, setNames(NULL, ...) echouerait.
  avant <- avant$couches %||% list()
  avant <- stats::setNames(avant, vapply(avant, function(e) e$id %||% "", ""))
  cle_ug <- .cle_fichiers(file.path(chemin, "data", c("parcels.gpkg", "ugs.json", "indicators.parquet")))
  # Les unites ne servent qu'au grisage, aux statistiques et aux contours :
  # en defaut, les cartes sortent sans elles et la raison est dite.
  ugs <- NULL
  ugs_lues <- FALSE
  raison_ugs <- NULL
  noter_ugs <- function(e) { raison_ugs <<- raison_ugs %||% .raison(e); NULL }
  lire_ugs <- function() {
    if (!ugs_lues) {
      ugs_lues <<- TRUE
      ugs <<- tryCatch(.ugs_rasters(id, chemin, langue), error = noter_ugs)
    }
    ugs
  }
  avec_ugs <- function(expr) tryCatch(expr, error = noter_ugs)
  rendre <- function(r, legende, fichier) {
    u <- lire_ugs()
    tryCatch(.rendre_png(r, legende, fichier, max_px, ugs = u), error = function(e) {
      if (is.null(u)) stop(e)
      # Si le rendu passe sans les unites, ce sont elles qui sont en defaut.
      rd <- .rendre_png(r, legende, fichier, max_px, ugs = NULL)
      noter_ugs(e)
      rd
    })
  }
  defauts <- list()
  insee <- tryCatch(as.character(.ns("load_parcels")(id)$code_insee[1]), error = function(e) NA)
  images <- character()
  traiter <- function(cc) {
    cle <- .cle_couche(cc, cle_ug, max_px, langue)
    e <- avant[[cc$id]]
    imgs <- file.path(dossier, c(e$image, vapply(e$frise %||% list(), function(x) x$image %||% "", "")))
    if (!is.null(e) && identical(e$cle, cle) && length(e$image) && all(file.exists(imgs))) {
      images <<- c(images, imgs)
      return(e)
    }
    r <- cc$lire()
    fichier <- file.path(dossier_img, paste0(cc$id, ".png"))
    rendu <- rendre(r, cc$legende, fichier)
    images <<- c(images, fichier)
    extra <- list(par_ug = avec_ugs(.stats_ug(r, cc$legende, lire_ugs())))
    if (!is.null(cc$frise)) {
      dates <- cc$dates_frise %||% .dates_frise(range(terra::values(cc$premiere, mat = FALSE), na.rm = TRUE))
      frise <- lapply(dates, function(d) {
        f <- file.path(dossier_img, paste0(cc$id, "_", gsub("-", "", d), ".png"))
        rd <- tryCatch(rendre(cc$frise(d), cc$legende, f), error = function(e) NULL)
        if (is.null(rd)) return(NULL)
        images <<- c(images, f)
        c(if (is.null(cc$premiere)) list(par_ug = avec_ugs(.stats_ug(cc$frise(d), cc$legende, lire_ugs()))),
          list(date = d, image = paste0("rasters/", basename(f))),
          if (!is.null(cc$libelle_date)) list(libelle = cc$libelle_date(d)))
      })
      extra$frise <- Filter(Negate(is.null), frise)
      if (!is.null(cc$premiere)) extra$serie_ug <- list(dates = dates, surfaces_ha = avec_ugs(.serie_frise_ug(r, cc$premiere, dates, lire_ugs())))
    }
    # Sans cle, une entree rendue sans ses unites sera refaite au prochain appel.
    if (is.null(raison_ugs)) extra$cle <- cle
    .entree_couche(cc, rendu, paste0("rasters/", basename(fichier)), extra)
  }
  entrees <- lapply(cat_r$couches, function(cc) {
    tryCatch(traiter(cc), error = function(e) {
      defauts[[cc$id]] <<- paste0(cc$libelle, " : ", .raison(e))
      NULL
    })
  })
  entrees <- unname(Filter(Negate(is.null), entrees))

  tx <- .textes_rasters(langue)
  ugs <- lire_ugs()
  fichier_ugs <- NULL
  if (!is.null(ugs)) {
    fichier_ugs <- avec_ugs({
      crs_m <- .crs_metrique(if (is.na(insee)) "" else insee)
      .ecrire_geojson(.simplifier_wgs84(ugs, 1, crs_m), file.path(dossier, "ugs.geojson"))
    })
  }
  absentes <- c(cat_r$absentes, defauts, if (!is.null(raison_ugs)) list(unites = raison_ugs))
  vars_regen <- if (!is.null(ugs)) sub("^regen_", "", grep("^regen_", names(ugs), value = TRUE)) else character()
  lu <- tryCatch(.lire_projet(id, langue), error = function(e) NULL)
  manifeste <- list(
    project_id = id, name = lu$synthese$name %||% id, langue = langue, genere_a = .maintenant(),
    theme_initial = theme,
    contexte = if (!is.null(ugs)) list(marge_m = .MARGE_UG_M, opacite = .OPACITE_CONTEXTE),
    themes = lapply(c("sante", "accessibilite", "regeneration"), function(t) list(id = t, libelle = tx[[t]])),
    couches = entrees,
    variables_ug = lapply(vars_regen, function(v) list(id = paste0("regen_", v), theme = "regeneration",
                                                        libelle = unname(tx$regen_var[v]))),
    absentes = absentes
  )
  writeLines(.json(manifeste), fichier_man, useBytes = TRUE)
  # Images d'une couche disparue ou d'une ancienne frise : retirees.
  vieilles <- setdiff(normalizePath(list.files(dossier_img, pattern = "\\.png$", full.names = TRUE)),
                      normalizePath(images))
  unlink(vieilles)
  list(projet = id, dossier = dossier,
       fichiers = list(manifeste = normalizePath(fichier_man), ugs = fichier_ugs,
                       images = unname(normalizePath(images))),
       taille_octets = sum(.taille(c(fichier_man, fichier_ugs, images))),
       couches = lapply(entrees, function(e) list(id = e$id, theme = e$theme, libelle = e$libelle,
                                                  date = e$date, n_frise = length(e$frise))),
       variables_ug = vapply(manifeste$variables_ug, `[[`, "", "id"),
       absentes = absentes)
}
