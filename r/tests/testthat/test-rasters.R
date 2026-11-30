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
  expect_setequal(names(cat_r$absentes), c("fordead", "reconfort", "regeneration"))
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
  expect_setequal(names(cat_r$absentes), c("accessibilite", "regeneration"))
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

test_that("projet migre sans source, RECONFORT seulement en Sen2Cor : non servi (D), meme avec reconfort_theia vide (E)", {
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor", "reconfort_sen2cor",
                    marqueur = TRUE, metadata = list(monitoring_zone_id = 7))
  expect_false(any(grepl("^reconfort", names(.catalogue_rasters(d, "fr")$couches))))
  dir.create(file.path(d, "cache", "layers", "reconfort_theia"))
  cat_r <- .catalogue_rasters(d, "fr")
  expect_false(any(grepl("^reconfort", names(cat_r$couches))))
  expect_true("fordead_severite" %in% names(cat_r$couches))
})

test_that("dossier suffixe d'une autre source que la source declaree : rien n'est servi ni etiquete", {
  # metadata.json declare theia, seules les couches sen2cor existent.
  d <- projet_sante(withr::local_tempdir(), "fordead_sen2cor", "fast_alert_mask_sen2cor",
                    "reconfort_sen2cor", metadata = list(monitoring_zone_id = 7, source_s2 = "theia"), marqueur = TRUE)
  expect_equal(.disposition_sante(d), "par_source")
  expect_match(.dossier_sante(d, "fordead")$dossier, "fordead_theia$")
  cat_r <- .catalogue_rasters(d, "fr")
  etiquettes <- unlist(lapply(cat_r$couches, function(cc) cc$source_s2))
  expect_false(any(c("fordead_severite", "fast_ndvi_count", "reconfort_classes") %in% names(cat_r$couches)))
  expect_false("sen2cor" %in% etiquettes)
  # Et la source declaree, quand son dossier existe, est celle qui est lue et etiquetee.
  dir.create(file.path(d, "cache", "layers", "fast_alert_mask_theia", "zone_7"), recursive = TRUE)
  file.copy(list.files(file.path(d, "cache", "layers", "fast_alert_mask_sen2cor", "zone_7"), full.names = TRUE),
            file.path(d, "cache", "layers", "fast_alert_mask_theia", "zone_7"))
  cat_r <- .catalogue_rasters(d, "fr")
  expect_equal(cat_r$couches$fast_ndvi_count$source_s2, "theia")
  expect_false("fordead_severite" %in% names(cat_r$couches))
})

test_that(".source_du_chemin lit le suffixe du dossier, pas un nom de projet", {
  lay <- "/x/sen2cor_projet/cache/layers"
  expect_equal(.source_du_chemin(file.path(lay, "reconfort_theia/zone_7/a.tif"), lay), "theia")
  expect_null(.source_du_chemin(file.path(lay, "reconfort/zone_7/a.tif"), lay))
  expect_null(.source_du_chemin(NULL))
})
