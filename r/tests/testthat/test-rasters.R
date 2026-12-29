# Lot 4 : rendu des rasters en PNG georeferences, sur des rasters fictifs.

raster_lambert <- function(valeurs, nrow = 20, ncol = 30, xmin = 843000, ymin = 6685000, res = 10) {
  r <- terra::rast(nrows = nrow, ncols = ncol, xmin = xmin, xmax = xmin + ncol * res,
                   ymin = ymin, ymax = ymin + nrow * res, crs = "EPSG:2154")
  terra::values(r) <- valeurs
  r
}

test_that(".colorer peint les classes, laisse transparentes celles sans couleur", {
  leg <- .legende_classes(0:2, c("sain", "faible", "fort"), c("#00ff00", "#ffff00", "#ff0000"), transparentes = 0)
  expect_null(leg$classes[[1]]$couleur)
  expect_equal(.colorer(c(0, 1, 2, NA, 7), leg), c(NA, "#ffff00", "#ff0000", NA, NA))
})

test_that(".colorer interpole une legende continue et borne aux extremes", {
  leg <- list(type = "continu", min = 0, max = 10, couleurs = list("#000000", "#FFFFFF"))
  expect_equal(.colorer(c(-5, 0, 5, 10, 20, NA), leg),
               c("#000000", "#000000", "#808080", "#FFFFFF", "#FFFFFF", NA))
})

test_that(".dates_frise : fins de mois sur deux ans au plus, fins d'annee au-dela, plafond", {
  j <- as.numeric(as.Date(c("2026-06-10", "2026-09-25")))
  expect_equal(.dates_frise(j), c("2026-06-30", "2026-07-31", "2026-08-31", "2026-09-25"))
  j <- as.numeric(as.Date(c("2019-01-03", "2026-09-25")))
  d <- .dates_frise(j)
  expect_equal(d[1], "2019-12-31")
  expect_equal(utils::tail(d, 1), "2026-09-25")
  expect_length(d, 8)
  j <- as.numeric(as.Date(c("1990-01-01", "2026-09-25")))
  d <- .dates_frise(j, max_n = 5)
  expect_lte(length(d), 6)
  expect_equal(utils::tail(d, 1), "2026-09-25")
  expect_equal(.dates_frise(c(NA_real_, NA_real_)), character())
})

test_that(".legende_niveaux traduit les classes, reprend les couleurs, rend hors foret transparent", {
  r <- raster_lambert(rep(1:4, length.out = 600))
  levels(r) <- data.frame(value = 1:4, classe = c("parcourable", "accessible", "non_accessible", "hors_foret"))
  leg <- .legende_niveaux(r, .textes_rasters("fr"))
  expect_equal(vapply(leg$classes, `[[`, "", "libelle"),
               c("Parcourable (engin)", "Accessible", "Non accessible", "Hors for\u00eat"))
  expect_equal(leg$classes[[1]]$couleur, "#2E7D32")
  expect_null(leg$classes[[4]]$couleur)
  r2 <- raster_lambert(rep(1:2, length.out = 600))
  levels(r2) <- data.frame(value = 1:2, classe_debardage = c("0-250", "> 2000"))
  leg2 <- .legende_niveaux(r2, .textes_rasters("en"))
  expect_equal(vapply(leg2$classes, `[[`, "", "libelle"), c("0\u2013250 m", "> 2000 m"))
})

test_that(".rendre_png ecrit une image RGBA et son emprise WGS84", {
  skip_if_not_installed("png")
  v <- rep(c(0, 1, 2), length.out = 600)
  v[1:30] <- NA
  r <- raster_lambert(v)
  leg <- .legende_classes(0:2, c("a", "b", "c"), c("#00ff00", "#ffff00", "#ff0000"), transparentes = 0)
  f <- withr::local_tempfile(fileext = ".png")
  rd <- .rendre_png(r, leg, f)
  expect_true(file.exists(f))
  img <- png::readPNG(f)
  expect_equal(dim(img)[3], 4L)
  expect_equal(c(rd$hauteur, rd$largeur), dim(img)[1:2])
  # La premiere ligne (NA) est transparente, des pixels peints existent.
  expect_true(all(img[1, , 4] == 0))
  expect_true(any(img[, , 4] == 1))
  # Emprise [[sud, ouest], [nord, est]] autour du raster, en degres.
  e <- rd$emprise
  expect_lt(e[[1]][1], e[[2]][1])
  expect_lt(e[[1]][2], e[[2]][2])
  centre <- sf::st_transform(sf::st_sfc(sf::st_point(c(843150, 6685100)), crs = 2154), 4326)
  xy <- sf::st_coordinates(centre)
  expect_true(xy[2] > e[[1]][1] && xy[2] < e[[2]][1] && xy[1] > e[[1]][2] && xy[1] < e[[2]][2])
})

test_that(".rendre_png agrege un raster plus grand que max_px", {
  skip_if_not_installed("png")
  r <- raster_lambert(seq_len(200 * 300), nrow = 200, ncol = 300, res = 1)
  leg <- .legende_continue(1, 60000, "viridis")
  f <- withr::local_tempfile(fileext = ".png")
  rd <- .rendre_png(r, leg, f, max_px = 100)
  expect_lte(max(rd$largeur, rd$hauteur), 110)
})

test_that(".rendre_png grise le contexte hors des unites, garde les couleurs dedans", {
  skip_if_not_installed("png")
  # Raster 300 x 200 m entierement rouge ; une seule unite sur le tiers ouest.
  r <- raster_lambert(rep(1, 600))
  leg <- .legende_classes(1, "fort", "#ff0000")
  ug <- sf::st_sf(ug_id = "ug_1", geometry = sf::st_sfc(sf::st_polygon(list(rbind(
    c(843000, 6685000), c(843100, 6685000), c(843100, 6685200), c(843000, 6685200), c(843000, 6685000)))),
    crs = 2154))
  f <- withr::local_tempfile(fileext = ".png")
  .rendre_png(r, leg, f, ugs = ug, marge_m = 0)
  img <- png::readPNG(f)
  milieu <- round(dim(img)[1] / 2)
  ouest <- img[milieu, 2, ]
  est <- img[milieu, dim(img)[2] - 1, ]
  # Dedans : rouge plein, opaque.
  expect_equal(unname(ouest), c(1, 0, 0, 1), tolerance = 0.01)
  # Dehors : gris (luminance du rouge), semi-transparent.
  expect_equal(est[1], est[2], tolerance = 0.01)
  expect_equal(est[1], 0.299, tolerance = 0.01)
  expect_equal(est[4], .OPACITE_CONTEXTE, tolerance = 0.01)
  # Sans unites : rendu d'origine, tout en rouge opaque.
  f2 <- withr::local_tempfile(fileext = ".png")
  .rendre_png(r, leg, f2)
  img2 <- png::readPNG(f2)
  expect_equal(unname(img2[milieu, dim(img2)[2] - 1, ]), c(1, 0, 0, 1), tolerance = 0.01)
})

test_that(".masque_ugs etend les unites de la marge, en metres vrais", {
  r <- raster_lambert(rep(1, 600))
  m <- terra::project(r, "EPSG:3857", method = "near")
  ug <- sf::st_sf(ug_id = "ug_1", geometry = sf::st_sfc(sf::st_polygon(list(rbind(
    c(843000, 6685000), c(843100, 6685000), c(843100, 6685200), c(843000, 6685200), c(843000, 6685000)))),
    crs = 2154))
  sans <- sum(.masque_ugs(m, ug, 0))
  avec <- sum(.masque_ugs(m, ug, 50))
  expect_gt(sans, 0)
  expect_lt(sans, length(terra::values(m[[1]], mat = FALSE)))
  expect_gt(avec, sans)
  expect_null(.masque_ugs(m, NULL))
})

test_that(".stats_ug et .serie_frise_ug resument une couche par unite", {
  # Deux unites : la moitie ouest et la moitie est du raster.
  ugs <- sf::st_sf(ug_id = c("ug_1", "ug_2"), geometry = sf::st_sfc(
    sf::st_polygon(list(rbind(c(843000, 6685000), c(843150, 6685000), c(843150, 6685200), c(843000, 6685200), c(843000, 6685000)))),
    sf::st_polygon(list(rbind(c(843150, 6685000), c(843300, 6685000), c(843300, 6685200), c(843150, 6685200), c(843150, 6685000)))),
    crs = 2154))
  sev <- raster_lambert(rep(c(rep(0, 15), rep(2, 15)), 20))  # 0 a l'ouest, 2 a l'est
  leg <- .legende_classes(0:4, letters[1:5], rep("#000000", 5), transparentes = 0)
  s <- .stats_ug(sev, leg, ugs)
  expect_equal(s$ug_1$parts$`0`, 1)
  expect_equal(s$ug_2$parts$`2`, 1)
  expect_equal(s$ug_2$surface_ha, 3)
  cont <- .stats_ug(raster_lambert(rep(5, 600)), .legende_continue(0, 10, "viridis"), ugs)
  expect_equal(cont$ug_1$moyenne, 5)
  # Premiere anomalie : la moitie nord detectee en 2025, la moitie sud en 2026.
  j25 <- as.numeric(as.Date("2025-07-01")); j26 <- as.numeric(as.Date("2026-07-01"))
  fa <- raster_lambert(c(rep(j25, 300), rep(j26, 300)))
  serie <- .serie_frise_ug(sev, fa, c("2025-12-31", "2026-12-31"), ugs)
  expect_equal(serie$ug_1, c(0, 0))
  expect_equal(serie$ug_2, c(1.5, 3))
})

test_that(".catalogue_rasters liste FAST et accessibilite, signale le reste", {
  skip_if_not_installed("png")
  d <- withr::local_tempdir()
  dir.create(file.path(d, "cache", "layers", "fast_alert_mask", "zone_7"), recursive = TRUE)
  dir.create(file.path(d, "cache", "accessibility"), recursive = TRUE)
  jsonlite::write_json(list(monitoring_zone_id = 7), file.path(d, "metadata.json"), auto_unbox = TRUE)
  terra::writeRaster(raster_lambert(rep(0:4, length.out = 600)),
                     file.path(d, "cache", "layers", "fast_alert_mask", "zone_7", "fast_alert_NDVI_count_abc.tif"))
  r <- raster_lambert(rep(1:4, length.out = 600))
  levels(r) <- data.frame(value = 1:4, classe = c("parcourable", "accessible", "non_accessible", "hors_foret"))
  terra::writeRaster(r, file.path(d, "cache", "accessibility", "acc_skidder.tif"))

  cat_r <- .catalogue_rasters(d, "fr")
  expect_setequal(names(cat_r$couches), c("fast_ndvi_count", "acc_skidder"))
  expect_equal(cat_r$zone, 7L)
  expect_setequal(names(cat_r$absentes), c("fordead", "reconfort", "icd", "regeneration"))
  expect_equal(cat_r$couches$fast_ndvi_count$theme, "sante")
  expect_equal(cat_r$couches$acc_skidder$theme, "accessibilite")
  expect_s4_class(cat_r$couches$acc_skidder$lire(), "SpatRaster")
  expect_true(nzchar(.cle_fichiers(cat_r$couches$acc_skidder$sources)))
  expect_equal(.cle_fichiers(file.path(d, "absent.tif")), "0")
})

# --- Dossiers par source (mission 111) ---------------------------------------

# Projet factice : FORDEAD (masque de severite), FAST (masque d'alerte) et
# RECONFORT (copies de la zone 7) rangees sous les dossiers donnes (noms
# relatifs a cache/layers).
projet_sante <- function(d, fordead, fast, reconfort, metadata = list(monitoring_zone_id = 7),
                         marqueur = FALSE) {
  lay <- file.path(d, "cache", "layers")
  ecrire <- function(dossier, nom, valeurs) {
    z <- file.path(lay, dossier, "zone_7")
    dir.create(z, recursive = TRUE, showWarnings = FALSE)
    terra::writeRaster(raster_lambert(valeurs), file.path(z, nom), overwrite = TRUE)
  }
  ecrire(fordead, "dieback_mask_20260101T000000.tif", rep(0:4, length.out = 600))
  ecrire(fast, "fast_alert_NDVI_count_abc.tif", rep(0:4, length.out = 600))
  for (n in c("mask", "score", "proba")) {
    ecrire(reconfort, sprintf("reconfort_%s_r1.tif", n), rep(c(1, 2, 3), length.out = 600))
  }
  if (!is.null(metadata)) jsonlite::write_json(metadata, file.path(d, "metadata.json"), auto_unbox = TRUE)
  if (marqueur) writeLines("{}", file.path(lay, ".migration_source_s2.json"))
  d
}

test_that("ancienne disposition : detectee, dossiers sans suffixe, comportement inchange", {
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort")
  expect_equal(.disposition_sante(d), "ancienne")
  lay <- file.path(d, "cache", "layers")
  expect_equal(.dossier_sante(d, "fordead")$dossier, file.path(lay, "fordead"))
  expect_equal(.dossier_sante(d, "fast")$dossier, file.path(lay, "fast_alert_mask"))
  expect_equal(.dossier_sante(d, "reconfort")$dossier, file.path(lay, "reconfort"))
  cat_r <- .catalogue_rasters(d, "fr")
  expect_true(all(c("fordead_severite", "fast_ndvi_count", "reconfort_classes") %in% names(cat_r$couches)))
  expect_equal(cat_r$zone, 7L)
  expect_null(cat_r$couches$fordead_severite$source_s2)
  expect_s4_class(cat_r$couches$fordead_severite$lire(), "SpatRaster")
})

test_that("projet migre, Sen2Cor : les trois methodes sont lues dans <dossier>_sen2cor", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_sen2cor", metadata = list(monitoring_zone_id = 7, source_s2 = "sen2cor"), marqueur = TRUE)
  expect_equal(.disposition_sante(d), "par_source")
  cat_r <- .catalogue_rasters(d, "fr")
  expect_true(all(c("fordead_severite", "fast_ndvi_count", "reconfort_classes") %in% names(cat_r$couches)))
  expect_setequal(names(cat_r$absentes), c("accessibilite", "regeneration", "icd"))
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes", "reconfort_score")) {
    expect_equal(cat_r$couches[[id]]$source_s2, "sen2cor", info = id)
    expect_true(all(grepl("_sen2cor/", cat_r$couches[[id]]$sources)), info = id)
  }
})

test_that("projet migre, THEIA : les trois methodes sont lues dans <dossier>_theia", {
  d <- projet_sante(withr::local_tempdir(), "fordead_theia", "fast_alert_mask_theia", "reconfort_theia",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  expect_equal(.disposition_sante(d), "par_source")
  cat_r <- .catalogue_rasters(d, "fr")
  expect_true(all(c("fordead_severite", "fast_ndvi_count", "reconfort_classes") %in% names(cat_r$couches)))
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes")) {
    expect_equal(cat_r$couches[[id]]$source_s2, "theia", info = id)
    expect_true(all(grepl("_theia/", cat_r$couches[[id]]$sources)), info = id)
  }
  e <- .entree_couche(cat_r$couches$fast_ndvi_count, list(emprise = NULL), "rasters/x.png")
  expect_equal(e$source_s2, "theia")
  expect_true(all(c("id", "theme", "libelle", "source", "date", "legende", "image") %in% names(e)))
})

test_that("source absente de metadata.json : chaque methode prend son defaut", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_theia", marqueur = TRUE)
  expect_null(.source_s2_projet(d))
  expect_equal(.dossier_sante(d, "fordead")$source, "sen2cor")
  expect_equal(.dossier_sante(d, "fast")$source, "sen2cor")
  expect_equal(.dossier_sante(d, "reconfort")$source, "theia")
  cat_r <- .catalogue_rasters(d, "fr")
  expect_equal(cat_r$couches$fordead_severite$source_s2, "sen2cor")
  expect_equal(cat_r$couches$fast_ndvi_count$source_s2, "sen2cor")
  expect_equal(cat_r$couches$reconfort_classes$source_s2, "theia")
})

test_that("zone de suivi retrouvee dans un dossier suffixe quand metadata.json ne la donne pas", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_theia", metadata = NULL, marqueur = TRUE)
  expect_equal(suppressWarnings(.zone_suivi(d)), 7L)
})

test_that("l'option du processus est restauree apres l'appel, allumee ou non au depart", {
  for (avant in list(NULL, FALSE, TRUE)) {
    withr::local_options(list(nemeton.dossiers_par_source = avant))
    d <- projet_sante(withr::local_tempdir(), "fordead_theia", "fast_alert_mask_theia", "reconfort_theia",
                      metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
    .catalogue_rasters(d, "fr")
    expect_identical(getOption("nemeton.dossiers_par_source"), avant)
    expect_identical(.avec_disposition("par_source", getOption("nemeton.dossiers_par_source")), TRUE)
    expect_identical(getOption("nemeton.dossiers_par_source"), avant)
  }
  # Meme quand l'appel echoue.
  withr::local_options(list(nemeton.dossiers_par_source = NULL))
  try(.avec_disposition("par_source", stop("boom")), silent = TRUE)
  expect_null(getOption("nemeton.dossiers_par_source"))
})

test_that("la cle du cache d'images change avec la source, a fichiers identiques", {
  cc <- list(sources = character(), source_s2 = "sen2cor")
  cle <- function(x) .cle_couche(x, "ug", 1600L, "fr")
  expect_false(identical(cle(cc), cle(modifyList(cc, list(source_s2 = "theia")))))
  expect_false(identical(cle(cc), cle(modifyList(cc, list(source_s2 = NULL)))))
  expect_identical(cle(cc), cle(cc))
})

test_that("source_s2 vient du dossier lu : ancien dossier non suffixe, aucune etiquette", {
  # metadata.json declare theia, mais les couches sont dans l'ancienne disposition.
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"))
  expect_equal(.disposition_sante(d), "ancienne")
  expect_null(.dossier_sante(d, "fordead")$source)
  cat_r <- .catalogue_rasters(d, "fr")
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes")) {
    expect_true(id %in% names(cat_r$couches), info = id)
    expect_null(cat_r$couches[[id]]$source_s2, info = id)
  }
  e <- .entree_couche(cat_r$couches$fast_ndvi_count, list(emprise = NULL), "rasters/x.png")
  expect_false("theia" %in% unlist(e$source_s2))
})

test_that("marqueur de migration seul : disposition par source (regle du coeur)", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_theia", marqueur = TRUE)
  expect_equal(nemeton::s2_disposition_projet(file.path(d, "cache", "layers")), "par_source")
  expect_equal(.disposition_sante(d), "par_source")
})

test_that("dossier suffixe sans marqueur : ancienne disposition (regle unique du coeur)", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_sen2cor")
  expect_equal(.disposition_sante(d), "ancienne")
})

test_that("projet jamais migre avec fordead_theia seul : FAST et RECONFORT restent servis", {
  d <- projet_sante(withr::local_tempdir(), "fordead_theia", "fast_alert_mask", "reconfort",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"))
  expect_equal(.disposition_sante(d), "ancienne")
  cat_r <- .catalogue_rasters(d, "fr")
  expect_true(all(c("fast_ndvi_count", "reconfort_classes") %in% names(cat_r$couches)))
  expect_false("fordead_severite" %in% names(cat_r$couches))
  expect_null(cat_r$couches$fast_ndvi_count$source_s2)
})

# --- Repli sur l'autre source (mission 126, decision de Pascal du 2026-11-30) --

test_that("projet migre sans source, RECONFORT seulement en Sen2Cor : servi en repli, etiquete", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_sen2cor",
                    marqueur = TRUE, metadata = list(monitoring_zone_id = 7))
  for (vide_theia in c(FALSE, TRUE)) {
    if (vide_theia) dir.create(file.path(d, "cache", "layers", "reconfort_theia"))
    cat_r <- .catalogue_rasters(d, "fr")
    rc <- cat_r$couches$reconfort_classes
    expect_false(is.null(rc), info = vide_theia)
    expect_equal(rc$source_s2, "sen2cor", info = vide_theia)
    expect_true(rc$source_s2_repli, info = vide_theia)
    expect_equal(rc$source_s2_libelle, "Sen2Cor (repli : Theia indisponible)")
    expect_true(all(grepl("reconfort_sen2cor/", rc$sources)))
    # FORDEAD et FAST, sur leur source par defaut (Sen2Cor) : pas de repli.
    expect_false(cat_r$couches$fordead_severite$source_s2_repli)
    expect_equal(cat_r$couches$fordead_severite$source_s2_libelle, "Sen2Cor")
  }
})

test_that("source declaree absente, autre source presente : servie, etiquetee repli, FR et EN", {
  # metadata.json declare theia, seules les couches sen2cor existent.
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_sen2cor", metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  expect_equal(.disposition_sante(d), "par_source")
  ds <- .dossier_sante(d, "fordead")
  expect_match(ds$dossier, "fordead_sen2cor$")
  expect_equal(ds$source, "sen2cor")
  expect_equal(ds$declaree, "theia")
  expect_true(ds$repli)
  expect_equal(names(ds$candidats), c("theia", "sen2cor", "ancien"))
  ids <- c("fordead_severite", "fast_ndvi_count", "reconfort_classes")
  cat_fr <- .catalogue_rasters(d, "fr")
  cat_en <- .catalogue_rasters(d, "en")
  tx_fr <- .textes_rasters("fr")
  for (id in ids) {
    cc <- cat_fr$couches[[id]]
    expect_false(is.null(cc), info = id)
    expect_equal(cc$source_s2, "sen2cor", info = id)
    expect_true(cc$source_s2_repli, info = id)
    expect_equal(cc$source_s2_libelle, "Sen2Cor (repli : Theia indisponible)", info = id)
    expect_match(cc$libelle, "Sen2Cor (repli : Theia indisponible)", fixed = TRUE, info = id)
    expect_true(all(grepl("_sen2cor/", cc$sources)), info = id)
    expect_equal(cat_en$couches[[id]]$source_s2_libelle, "Sen2Cor (fallback: Theia unavailable)", info = id)
    expect_match(cat_en$couches[[id]]$libelle, "(fallback: Theia unavailable)", fixed = TRUE, info = id)
  }
  expect_equal(cat_fr$couches$fordead_severite$libelle,
               paste(tx_fr$fordead_severite, "Sen2Cor (repli : Theia indisponible)", sep = " \u00b7 "))
  e <- .entree_couche(cat_fr$couches$fordead_severite, list(emprise = NULL), "rasters/x.png")
  expect_true(e$source_s2_repli)
  expect_equal(e$source_s2_libelle, "Sen2Cor (repli : Theia indisponible)")
  cle_repli <- .cle_couche(cat_fr$couches$fast_ndvi_count, "ug", 1600L, "fr")

  # Retour de la source declaree : elle est lue, sans repli, et la cle change.
  lay <- file.path(d, "cache", "layers")
  dir.create(file.path(lay, "fast_alert_mask_theia", "zone_7"), recursive = TRUE)
  file.copy(list.files(file.path(lay, "fast_alert_mask_sen2cor", "zone_7"), full.names = TRUE),
            file.path(lay, "fast_alert_mask_theia", "zone_7"))
  cat_r <- .catalogue_rasters(d, "fr")
  fa <- cat_r$couches$fast_ndvi_count
  expect_equal(fa$source_s2, "theia")
  expect_false(fa$source_s2_repli)
  expect_equal(fa$source_s2_libelle, "Theia")
  expect_equal(fa$libelle, sprintf(tx_fr$fast, "NDVI", "count"))
  expect_true(all(grepl("_theia/", fa$sources)))
  expect_false(identical(.cle_couche(fa, "ug", 1600L, "fr"), cle_repli))
  # FORDEAD, sans dossier theia, reste en repli.
  expect_true(cat_r$couches$fordead_severite$source_s2_repli)
})

test_that("source declaree presente : lue, sans repli, libelle inchange", {
  d <- projet_sante(withr::local_tempdir(), "fordead_theia", "fast_alert_mask_theia", "reconfort_theia",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  # L'autre source existe aussi : elle n'est jamais servie a la place.
  projet_sante(d, "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_sen2cor",
               metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  tx <- .textes_rasters("fr")
  cat_r <- .catalogue_rasters(d, "fr")
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes")) {
    cc <- cat_r$couches[[id]]
    expect_equal(cc$source_s2, "theia", info = id)
    expect_false(cc$source_s2_repli, info = id)
    expect_equal(cc$source_s2_libelle, "Theia", info = id)
    expect_true(all(grepl("_theia/", cc$sources)), info = id)
  }
  expect_equal(cat_r$couches$fordead_severite$libelle, tx$fordead_severite)
  expect_equal(cat_r$couches$reconfort_classes$libelle, tx$reconfort_classes)
})

test_that("projet migre, deux sources absentes, ancien dossier present : servi sans etiquette", {
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  expect_equal(.disposition_sante(d), "par_source")
  ds <- .dossier_sante(d, "fast")
  expect_equal(ds$dossier, file.path(d, "cache", "layers", "fast_alert_mask"))
  expect_null(ds$source)
  expect_false(ds$repli)
  cat_r <- .catalogue_rasters(d, "fr")
  tx <- .textes_rasters("fr")
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes")) {
    cc <- cat_r$couches[[id]]
    expect_false(is.null(cc), info = id)
    expect_null(cc$source_s2, info = id)
    expect_false(cc$source_s2_repli, info = id)
    expect_null(cc$source_s2_libelle, info = id)
  }
  expect_equal(cat_r$couches$fordead_severite$libelle, tx$fordead_severite)
})

test_that("FAST : l'etiquette du fichier prime sur son dossier, libelle factuel", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_theia",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "sen2cor"), marqueur = TRUE)
  f <- list.files(file.path(d, "cache", "layers", "fast_alert_mask_sen2cor", "zone_7"), full.names = TRUE)
  r <- terra::rast(f) * 1
  terra::metags(r) <- c(source_s2 = "theia")
  unlink(f)
  terra::writeRaster(r, f)
  cc <- .catalogue_rasters(d, "fr")$couches$fast_ndvi_count
  expect_equal(cc$source_s2, "theia")
  expect_true(cc$source_s2_repli)
  expect_equal(cc$source_s2_libelle, "Theia (source d\u00e9clar\u00e9e : Sen2Cor)")
  expect_equal(.catalogue_rasters(d, "en")$couches$fast_ndvi_count$source_s2_libelle,
               "Theia (declared source: Sen2Cor)")
})

test_that("ancienne disposition : memes dossiers, memes etiquettes, aucun champ nouveau", {
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"))
  # Des dossiers suffixes sans marqueur ne changent rien.
  projet_sante(d, "fordead_sen2cor", "fast_alert_mask_theia", "reconfort_theia",
               metadata = list(monitoring_zone_id = 7, source_s2 = "theia"))
  expect_equal(.disposition_sante(d), "ancienne")
  lay <- file.path(d, "cache", "layers")
  for (m in c("fordead", "fast", "reconfort")) {
    ds <- .dossier_sante(d, m)
    expect_equal(ds$dossier, file.path(lay, .DOSSIERS_SANTE[[m]]), info = m)
    expect_null(ds$source, info = m)
    expect_false(ds$repli, info = m)
  }
  tx <- .textes_rasters("fr")
  cat_r <- .catalogue_rasters(d, "fr")
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes")) {
    cc <- cat_r$couches[[id]]
    expect_null(cc$source_s2, info = id)
    expect_false("source_s2_repli" %in% names(cc), info = id)
    expect_false("source_s2_libelle" %in% names(cc), info = id)
    expect_false(any(grepl("_(sen2cor|theia)/", cc$sources)), info = id)
    e <- .entree_couche(cc, list(emprise = NULL), "rasters/x.png")
    expect_false(any(c("source_s2_repli", "source_s2_libelle") %in% names(e)), info = id)
  }
  expect_equal(cat_r$couches$fordead_severite$libelle, tx$fordead_severite)
  expect_equal(cat_r$couches$reconfort_classes$libelle, tx$reconfort_classes)
  expect_equal(cat_r$couches$fast_ndvi_count$libelle, sprintf(tx$fast, "NDVI", "count"))
})

test_that("la cle du cache d'images change avec le repli, a source et fichiers identiques", {
  cc <- list(sources = character(), source_s2 = "sen2cor", source_s2_repli = FALSE)
  cle <- function(x) .cle_couche(x, "ug", 1600L, "fr")
  expect_false(identical(cle(cc), cle(modifyList(cc, list(source_s2_repli = TRUE)))))
  expect_identical(cle(cc), cle(modifyList(cc, list(source_s2_repli = NULL))))
})

test_that(".source_du_chemin lit le suffixe du dossier, pas un nom de projet", {
  lay <- "/x/sen2cor_projet/cache/layers"
  expect_equal(.source_du_chemin(file.path(lay, "reconfort_theia/zone_7/a.tif"), lay), "theia")
  expect_null(.source_du_chemin(file.path(lay, "reconfort/zone_7/a.tif"), lay))
  expect_null(.source_du_chemin(NULL))
})

# --- Relecture de 0c9cac3 (mission 126) ---------------------------------------

# Date de premiere anomalie FORDEAD (jours depuis 1970) dans `<dossier>/zone_7/model_r1`.
ecrire_premiere <- function(d, dossier) {
  z <- file.path(d, "cache", "layers", dossier, "zone_7", "model_r1")
  dir.create(z, recursive = TRUE, showWarnings = FALSE)
  terra::writeRaster(raster_lambert(rep(c(19000, 19500, NA), length.out = 600)),
                     file.path(z, "first_anomaly.tif"), overwrite = TRUE)
}

# Aucun libelle d'une couche ne doit dire "source declaree : <la source lue>".
libelles_sante <- function(cat_r) {
  unlist(lapply(cat_r$couches, function(cc) c(cc$libelle, cc[["source_s2_libelle"]])))
}

test_that("FORDEAD : une date de premiere anomalie d'une autre source que le masque n'est pas servie", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_sen2cor", metadata = list(monitoring_zone_id = 7, source_s2 = "theia"),
                    marqueur = TRUE)
  ecrire_premiere(d, "fordead_theia")
  for (langue in c("fr", "en")) {
    cat_r <- .catalogue_rasters(d, langue)
    sev <- cat_r$couches$fordead_severite
    expect_equal(sev$source_s2, "sen2cor", info = langue)
    expect_true(sev$source_s2_repli, info = langue)
    expect_false("fordead_premiere_anomalie" %in% names(cat_r$couches), info = langue)
    expect_null(sev$frise, info = langue)
    expect_null(sev$premiere, info = langue)
    expect_false(any(grepl("(source déclarée : Theia)", libelles_sante(cat_r), fixed = TRUE)))
    expect_false(any(grepl("(declared source: Theia)", libelles_sante(cat_r), fixed = TRUE)))
  }
  # La date existe aussi dans la source du masque : elle est servie, en repli.
  ecrire_premiere(d, "fordead_sen2cor")
  cat_r <- .catalogue_rasters(d, "fr")
  pa <- cat_r$couches$fordead_premiere_anomalie
  expect_false(is.null(pa))
  expect_equal(pa$source_s2, "sen2cor")
  expect_true(pa$source_s2_repli)
  expect_equal(pa$source_s2_libelle, "Sen2Cor (repli : Theia indisponible)")
  expect_false(is.null(cat_r$couches$fordead_severite$frise))
  expect_false(any(grepl("(source déclarée : Theia)", libelles_sante(cat_r), fixed = TRUE)))
})

test_that("FORDEAD : masque de l'ancien dossier, date dans un dossier par source, date ecartee", {
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  ecrire_premiere(d, "fordead_theia")
  cat_r <- .catalogue_rasters(d, "fr")
  sev <- cat_r$couches$fordead_severite
  expect_false(is.null(sev))
  expect_null(sev$source_s2)
  expect_false(sev$source_s2_repli)
  expect_false("fordead_premiere_anomalie" %in% names(cat_r$couches))
  expect_null(sev$frise)
  expect_false(any(grepl("_(sen2cor|theia)/", sev$sources)))
})

test_that("dossier declare present mais vide : FORDEAD et FAST se replient sur l'autre source", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_sen2cor", metadata = list(monitoring_zone_id = 7, source_s2 = "theia"),
                    marqueur = TRUE)
  lay <- file.path(d, "cache", "layers")
  for (vide in list(c("fordead_theia", "fast_alert_mask_theia"),
                    file.path(c("fordead_theia", "fast_alert_mask_theia"), "zone_7"))) {
    for (v in vide) dir.create(file.path(lay, v), recursive = TRUE, showWarnings = FALSE)
    for (langue in c("fr", "en")) {
      cat_r <- .catalogue_rasters(d, langue)
      attendu <- if (langue == "fr") "Sen2Cor (repli : Theia indisponible)" else "Sen2Cor (fallback: Theia unavailable)"
      for (id in c("fordead_severite", "fast_ndvi_count")) {
        cc <- cat_r$couches[[id]]
        expect_false(is.null(cc), info = paste(id, langue))
        expect_equal(cc$source_s2, "sen2cor", info = paste(id, langue))
        expect_true(cc$source_s2_repli, info = paste(id, langue))
        expect_equal(cc$source_s2_libelle, attendu, info = paste(id, langue))
        expect_true(all(grepl("_sen2cor/", cc$sources)), info = paste(id, langue))
      }
    }
  }
})

test_that(".source_lue : repli recalcule contre la source declaree, dossier du chemin lu", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_sen2cor", metadata = list(monitoring_zone_id = 7, source_s2 = "theia"),
                    marqueur = TRUE)
  lay <- file.path(d, "cache", "layers")
  ds <- .dossier_sante(d, "reconfort", "par_source", "theia")
  x <- structure(list(), source_s2 = "theia", source_s2_repli = TRUE)
  lu <- .source_lue(x, ds, "par_source")
  expect_equal(lu$source, "theia")
  expect_false(lu$repli)
  expect_equal(lu$dossier, file.path(lay, "reconfort_theia"))
  y <- structure(list(), source_s2 = "sen2cor", source_s2_repli = FALSE)
  expect_true(.source_lue(y, ds, "par_source")$repli)
  # Le dossier vient du chemin reellement lu, pas de l'etiquette.
  expect_equal(.source_lue(x, ds, "par_source", chemin = file.path(lay, "reconfort/zone_7/a.tif"))$dossier,
               file.path(lay, "reconfort"))
  expect_equal(.source_lue(x, ds, "par_source", chemin = file.path(lay, "reconfort_sen2cor/zone_7/a.tif"))$dossier,
               file.path(lay, "reconfort_sen2cor"))
  expect_equal(.source_lue(x, ds, "par_source", chemin = NA_character_)$dossier, file.path(lay, "reconfort_theia"))
})

test_that("par source, source inconnue : source_s2_libelle present a null dans l'entree", {
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  cat_r <- .catalogue_rasters(d, "fr")
  for (id in c("fordead_severite", "fast_ndvi_count", "reconfort_classes")) {
    cc <- cat_r$couches[[id]]
    expect_true("source_s2_libelle" %in% names(cc), info = id)
    e <- .entree_couche(cc, list(emprise = NULL), "rasters/x.png")
    expect_true(all(c("source_s2_repli", "source_s2_libelle") %in% names(e)), info = id)
    expect_null(e$source_s2_libelle, info = id)
    expect_match(.json(e), "\"source_s2_libelle\":null", fixed = TRUE, info = id)
  }
})

test_that("la cle du cache d'images change avec le libelle de source", {
  cc <- list(sources = character(), source_s2 = "theia", source_s2_repli = TRUE,
             source_s2_libelle = "Theia (repli : Sen2Cor indisponible)")
  cle <- function(x) .cle_couche(x, "ug", 1600L, "fr")
  expect_false(identical(cle(cc), cle(modifyList(cc, list(source_s2_libelle = "Theia (source déclarée : Sen2Cor)")))))
  expect_identical(cle(cc), cle(cc))
})

# Mission 393 : une couche ou des unites en defaut ne font pas perdre les cartes.
couche_fictive <- function(id, lire) {
  list(id = id, theme = "accessibilite", libelle = toupper(id), source = "test",
       legende = .legende_classes(1:2, c("a", "b"), c("#00ff00", "#ff0000")),
       lire = lire, sources = character())
}

paquet_fictif <- function(couches, env = parent.frame()) {
  d <- withr::local_tempdir(.local_envir = env)
  dir.create(file.path(d, "rasters"))
  cat_r <- list(couches = stats::setNames(couches, vapply(couches, `[[`, "", "id")),
                absentes = list(fast = "a produire"))
  res <- .paquet_rasters("fictif", d, cat_r, d, file.path(d, "rasters"), "fr", 1600L)
  list(res = res, man = jsonlite::read_json(file.path(d, "rasters.json")))
}

bonne <- function() raster_lambert(rep(1:2, length.out = 600))

test_that("premier rendu sans manifeste, et couche en defaut rendue absente avec sa raison", {
  skip_if_not_installed("png")
  testthat::local_mocked_bindings(.ugs_rasters = function(...) NULL)
  p <- paquet_fictif(list(couche_fictive("cassee", function() stop("fichier illisible")),
                          couche_fictive("saine", bonne)))
  expect_equal(vapply(p$man$couches, `[[`, "", "id"), "saine")
  expect_match(p$res$absentes$cassee, "CASSEE.*fichier illisible")
  expect_match(p$man$absentes$cassee, "fichier illisible")
  expect_equal(p$res$absentes$fast, "a produire")
})

test_that("unites illisibles ou de geometrie en defaut : les cartes sortent, la raison est dite", {
  skip_if_not_installed("png")
  testthat::local_mocked_bindings(.ugs_rasters = function(...) stop("orientationIndex NaN"))
  p <- paquet_fictif(list(couche_fictive("saine", bonne)))
  expect_length(p$man$couches, 1L)
  expect_match(p$man$absentes$unites, "orientationIndex")
  expect_null(p$man$couches[[1]]$cle)

  ug <- sf::st_sf(ug_id = "1", label = "UG 1",
                  geometry = sf::st_sfc(sf::st_point(c(843100, 6685100)), crs = 2154))
  testthat::local_mocked_bindings(.ugs_rasters = function(...) ug,
                                  .masque_ugs = function(m, ugs, ...) if (!is.null(ugs)) stop("masque NaN"))
  p <- paquet_fictif(list(couche_fictive("saine", bonne)))
  expect_length(p$man$couches, 1L)
  expect_match(p$man$absentes$unites, "masque NaN")
})

# Mission 393, reprise : rangement par methode, raisons sans chemin, tampon metrique.
test_that("rangement par methode (fast/alert_mask_<src>, fordead/<src>, reconfort/<src>) lu, l'ancien aussi", {
  d <- withr::local_tempdir()
  lay <- file.path(d, "cache", "layers")
  poser <- function(...) {
    z <- file.path(lay, ..., "zone_7")
    dir.create(z, recursive = TRUE)
    terra::writeRaster(raster_lambert(rep(0:4, length.out = 600)), file.path(z, "fast_alert_NDVI_count_abc.tif"))
  }
  poser("fast", "alert_mask_theia")
  dir.create(file.path(lay, "fordead", "theia"), recursive = TRUE)
  dir.create(file.path(lay, "reconfort", "sen2cor"), recursive = TRUE)
  writeLines("{}", file.path(lay, ".migration_source_s2.json"))
  writeLines('{"monitoring_zone_id":7}', file.path(d, "metadata.json"))
  for (m in list(c("fordead", "fordead/theia", "theia"), c("reconfort", "reconfort/sen2cor", "sen2cor"))) {
    x <- .dossier_sante(d, m[1], "par_source", source = NULL)
    expect_equal(x$dossier, file.path(lay, m[2]))
    expect_equal(x$source, m[3])
    # le coeur recoit toujours l'ancien chemin
    expect_equal(x$candidats$ancien, file.path(lay, m[1]))
  }
  expect_equal(.zone_suivi(withr::local_tempdir(), "par_source"), NA_integer_)
  unlink(file.path(d, "metadata.json"))
  expect_equal(.zone_suivi(d, "par_source"), 7L)
  writeLines('{"monitoring_zone_id":7}', file.path(d, "metadata.json"))
  cat_r <- .catalogue_rasters(d, "fr")
  expect_true("fast_ndvi_count" %in% names(cat_r$couches))
  expect_equal(cat_r$couches$fast_ndvi_count$source_s2, "theia")
  expect_false("fast" %in% names(cat_r$absentes))
})

test_that("couche d'accessibilite abimee : absente avec sa raison, les autres sortent", {
  d <- withr::local_tempdir()
  acc <- file.path(d, "cache", "accessibility")
  dir.create(acc, recursive = TRUE)
  f <- file.path(acc, c("acc_skidder.tif", "acc_porteur.tif", "acc_camion_dfci.tif"))
  for (x in f) terra::writeRaster(raster_lambert(rep(1:2, length.out = 600)), x, datatype = "INT1U")
  writeLines("pas un tif", f[2])
  writeBin(readBin(f[3], "raw", file.size(f[3]) %/% 2), f[3])  # tronque
  cat_r <- suppressWarnings(.catalogue_rasters(d, "fr"))
  expect_equal(names(cat_r$couches), "acc_skidder")
  for (id in c("acc_porteur", "acc_camion_dfci")) {
    expect_match(cat_r$absentes[[id]], paste0(.textes_rasters("fr")[[id]], " : "), fixed = TRUE)
    expect_false(grepl(d, cat_r$absentes[[id]], fixed = TRUE))
  }
  expect_null(cat_r$absentes$accessibilite)
})

test_that("une raison ne porte aucun chemin local", {
  skip_if_not_installed("png")
  testthat::local_mocked_bindings(.ugs_rasters = function(...) stop("cannot open '/home/x/Mes forets/ugs.json'"))
  p <- paquet_fictif(list(couche_fictive("cassee", function() stop("~/.cache/a/b.tif: illisible")),
                          couche_fictive("saine", bonne)))
  expect_equal(p$man$absentes$unites, "cannot open 'ugs.json'")
  expect_equal(p$man$absentes$cassee, "CASSEE : b.tif: illisible")
  expect_equal(.raison(simpleError("C:\\Users\\x\\rasters.json et/ou rien")), "rasters.json et/ou rien")
})

test_that("statistiques par unite en defaut : la carte sort, la raison est dite", {
  skip_if_not_installed("png")
  ug <- sf::st_sf(ug_id = "1", label = "UG 1", geometry = sf::st_sfc(sf::st_polygon(list(rbind(
    c(843050, 6685050), c(843150, 6685050), c(843150, 6685150), c(843050, 6685050)))), crs = 2154))
  testthat::local_mocked_bindings(.ugs_rasters = function(...) ug, .stats_ug = function(...) stop("stats NaN"))
  p <- paquet_fictif(list(couche_fictive("saine", bonne)))
  expect_length(p$man$couches, 1L)
  expect_equal(p$man$absentes$unites, "stats NaN")
  expect_null(p$man$couches[[1]]$cle)
})

test_that(".masque_ugs : marge en metres, meme avec s2 coupe", {
  s2 <- suppressMessages(sf::sf_use_s2(FALSE))
  withr::defer(suppressMessages(sf::sf_use_s2(s2)))
  ug <- sf::st_sf(ug_id = "1", geometry = sf::st_sfc(sf::st_polygon(list(rbind(
    c(5, 47), c(5.002, 47), c(5.002, 47.002), c(5, 47.002), c(5, 47)))), crs = 4326))
  centre <- sf::st_coordinates(sf::st_transform(sf::st_sfc(sf::st_point(c(5.001, 47.001)), crs = 4326), 3857))
  m <- terra::rast(xmin = centre[1] - 2000, xmax = centre[1] + 2000, ymin = centre[2] - 2000,
                   ymax = centre[2] + 2000, resolution = 10, crs = "EPSG:3857")
  dedans <- suppressWarnings(suppressMessages(.masque_ugs(m, ug, 100)))
  # carre d'environ 152 x 222 m, marge 100 m
  hectares <- sum(dedans) * (10 * cos(47 * pi / 180))^2 / 1e4
  expect_gt(hectares, 13)
  expect_lt(hectares, 17)
})

# ---- ICD (mission 405) ----
projet_icd <- function(d, dossier = "icd/sen2cor", temoin = list(annees = 2024:2025, annee_provisoire = 2025L),
                       abimees = character()) {
  lay <- file.path(d, "cache", "layers")
  z <- file.path(lay, dossier, "zone_7")
  dir.create(file.path(z, "annuel"), recursive = TRUE)
  for (an in c("2024", "2025")) {
    f <- file.path(z, "annuel", paste0(an, ".tif"))
    r <- raster_lambert(rep(0:4, length.out = 600))
    names(r) <- "niveau"
    if (an %in% abimees) writeLines("pas un tif", f) else terra::writeRaster(r, f)
  }
  if (!is.null(temoin)) jsonlite::write_json(temoin, file.path(z, "app_icd.json"), auto_unbox = TRUE)
  jsonlite::write_json(list(monitoring_zone_id = 7, source_s2 = "sen2cor"),
                       file.path(d, "metadata.json"), auto_unbox = TRUE)
  writeLines("{}", file.path(lay, ".migration_source_s2.json"))
  d
}

test_that("ICD : niveaux 0 a 4 de l'application, une image par annee, provisoire dite", {
  for (dossier in c("icd/sen2cor", "icd_sen2cor")) {
    cc <- .catalogue_rasters(projet_icd(withr::local_tempdir(), dossier), "fr")$couches$icd
    expect_equal(cc$theme, "sante")
    expect_equal(cc$dates_frise, c("2024", "2025"))
    expect_equal(cc$libelle_date("2025"), "2025 (provisoire)")
    expect_equal(cc$libelle_date("2024"), "2024")
    expect_equal(cc$source_s2, "sen2cor")
    expect_equal(vapply(cc$legende$classes, function(k) k$couleur, ""),
                 c("#ffffb2", "#fecc5c", "#fd8d3c", "#e31a1c", "#800026"))
    expect_equal(cc$legende$classes[[5]]$libelle, "4 \u00b7 alerte r\u00e9p\u00e9t\u00e9e")
    expect_equal(as.vector(terra::values(cc$frise("2024")))[1:5], 0:4)
    expect_null(cc$note)
  }
})

test_that("ICD : avertissements des poids modifies et des coupes non retirees", {
  d <- projet_icd(withr::local_tempdir(), temoin = list(annees = 2024:2025, coupes_retirees = FALSE,
                                                        poids = list(chene = list(NDVI = 1))))
  note <- .catalogue_rasters(d, "fr")$couches$icd$note
  expect_match(note, "Poids modifi")
  expect_match(note, "Coupes rases non retir")
})

test_that("ICD abime ou absent : raison dans absentes, les autres cartes sortent", {
  une <- .catalogue_rasters(projet_icd(withr::local_tempdir(), abimees = "2024"), "fr")$couches$icd
  expect_equal(une$dates_frise, "2025")
  expect_match(une$note, "illisibles : 2024")
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_sen2cor",
                    metadata = list(monitoring_zone_id = 7, source_s2 = "sen2cor"), marqueur = TRUE)
  expect_match(.catalogue_rasters(d, "fr")$absentes$icd, "Calculer l'ICD")
  projet_icd_abime <- projet_icd(withr::local_tempdir(), abimees = c("2024", "2025"))
  cat_r <- .catalogue_rasters(projet_icd_abime, "fr")
  expect_null(cat_r$couches$icd)
  expect_match(cat_r$absentes$icd, "ICD")
  expect_false(grepl(projet_icd_abime, cat_r$absentes$icd, fixed = TRUE))
})

test_that("une raison en UTF-8 invalide ne fait pas tout perdre", {
  expect_match(.raison(simpleError("fichier \xff abime")), "abime")
})

test_that("ICD : la legende dit les classes concernees (alerte ou au-dela), pareil pour RECONFORT", {
  cc <- .catalogue_rasters(projet_icd(withr::local_tempdir()), "fr")$couches$icd
  expect_equal(as.integer(cc$legende$concernees), 2:4)
  expect_match(cc$source, "Sen2Cor")
  d <- projet_sante(withr::local_tempdir(), "fordead", "fast_alert_mask", "reconfort")
  cl <- .catalogue_rasters(d, "fr")$couches$reconfort_classes$legende
  expect_equal(as.integer(cl$concernees), 2:3)
})

test_that("ICD : une annee abimee en son milieu est dite illisible", {
  d <- projet_icd(withr::local_tempdir())
  f <- file.path(d, "cache", "layers", "icd", "sen2cor", "zone_7", "annuel", "2024.tif")
  r <- terra::rast(nrows = 400, ncols = 400, xmin = 0, xmax = 4000, ymin = 0, ymax = 4000, crs = "EPSG:2154")
  terra::values(r) <- rep(0:4, length.out = 160000)
  names(r) <- "niveau"
  terra::writeRaster(r, f, overwrite = TRUE)
  octets <- readBin(f, "raw", file.size(f))
  milieu <- seq(round(length(octets) * 0.4), round(length(octets) * 0.6))
  octets[milieu] <- as.raw(0xff)
  writeBin(octets, f)
  # Le defaut vise : la lecture avertit, sans erreur.
  expect_warning(terra::global(terra::rast(f), "max", na.rm = TRUE))
  cc <- .catalogue_rasters(d, "fr")$couches$icd
  expect_equal(cc$dates_frise, "2025")
  expect_match(cc$note, "illisibles : 2024")
})
