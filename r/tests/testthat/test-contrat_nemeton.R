# Contrat nemeton -> nemetonmcp (mission 016).
#
# ## Ce que nemetonmcp lit dans nemeton
#
# `nemetonmcp` appelle 15 fonctions exportees du coeur `nemeton` (toujours en
# `nemeton::nom()`, declare dans `Imports` de r/DESCRIPTION), et lit des
# colonnes dans deux tables qu'il rend :
#
#   fichier            fonction(s)                                  lecture
#   -----------------  -------------------------------------------  ----------------------------
#   R/atlas.R          get_famille_col, list_indicators,            colonne d'une famille ;
#                      normalize_indicator                          codes d'indicateurs (character)
#   R/regeneration.R   regen_rank_species, regen_tmin_decennale,    classement long (8 colonnes) +
#                      european_species_                            attr exclus_froid ;
#                      tolerances                                   traits (code, frost_winter_min_c,
#                                                                   thermophily)
#   R/connaissances.R  db_connect, db_disconnect,                   -
#                      retrieve_knowledge, format_citations
#   R/rasters.R        read_fordead_dieback_mask,                   manifeste RECONFORT (colonnes
#                      read_fordead_layer, reconfort_cache_manifest ci-dessous) ; attributs
#                      read_fast_alert_mask, s2_disposition_projet  source_s2 et source_s2_repli
#                                                                   (projet range par source)
#
# Les tests de nemetonmcp (test-connaissances.R) utilisent en outre
# `nemeton::enable_rag()` et `nemeton::ingest_knowledge_document()` (arguments
# verrouilles) et simulent `nemeton:::.mistral_embed` (objet interne, existence
# verrouillee).
#
# Ce test verrouille ces objets : une fonction renommee, retiree, ou dont les
# arguments changent fait echouer la CI ici, pas chez l'utilisateur. Changer
# ces tables = changer le contrat : prevenir `nemeton` et mettre ce bloc a
# jour. Le dernier test relit r/R/ et echoue si le code appelle un objet de
# `nemeton` absent des tables.
#
# `nemeton` est dans `Imports` : la CI l'installe (job `r` de ci.yml), donc ce
# test ne saute jamais sur `nemeton`. Seule exception : la relecture des
# sources (dernier test) saute sous covr (variable R_COVR), qui execute les
# tests depuis le paquet installe, sans r/R/*.R. Hors covr, un r/R/ deplace
# ou vide fait echouer le test.

# Fonctions : noms des arguments, dans l'ordre (formals()).
.contrat_nemeton_fonctions <- list(
  get_famille_col             = c("code"),
  list_indicators             = c("category", "return_type", "conditionnels"),
  normalize_indicator         = c("indicator", "values", "statut"),
  regen_rank_species          = c("units", "species_pool", "top_n", "weights", "exclude_invasive",
                                  "region", "cover_col", "lai_col", "extinction_k", "id_col",
                                  "include_atlas", "..."),
  regen_tmin_decennale        = c("units", "tn", "years", "prob", "source", "cache_dir", "version",
                                  "progress_callback"),
  european_species_tolerances = c("statut", "confiance", "type", "include_invasif"),
  retrieve_knowledge          = c("con", "query", "top_k", "family_codes", "profile_codes",
                                  "min_similarity", "lang", "embed_provider", "api_key"),
  db_connect                  = c("url", "read_only", "connect_timeout"),
  db_disconnect               = c("con"),
  format_citations            = c("retrieved_chunks", "format", "lang"),
  read_fordead_dieback_mask   = c("con", "zone_id", "run_id", "cache_dir", "apply_zone_mask",
                                  "mask_polygon", "source_s2"),
  read_fordead_layer          = c("con", "zone_id", "layer", "run_id", "cache_dir",
                                  "apply_zone_mask", "mask_polygon", "source_s2"),
  icd_poids_defaut            = character(),
  icd_poids_valider           = c("poids"),
  read_icd_raster             = c("zone_id", "annee", "result_dir", "layer", "a_date", "source_s2"),
  read_fast_alert_mask        = c("con", "zone_id", "run_id", "cache_dir", "apply_zone_mask",
                                  "mask_polygon", "source_s2"),
  reconfort_cache_manifest    = c("cache_dir", "zone_id", "run_id", "include_range", "source_s2"),
  s2_disposition_projet       = c("cache_layers_dir")
)

# Fonctions utilisees par les tests de nemetonmcp seulement (signature).
.contrat_nemeton_fonctions_tests <- list(
  enable_rag                = c("con"),
  ingest_knowledge_document = c("con", "source", "metadata", "chunk_size", "chunk_overlap",
                                "embed_provider", "api_key")
)

# Colonnes du manifeste RECONFORT lues par R/rasters.R (l'appel est dans un
# tryCatch : une casse serait silencieuse, d'ou ce verrou).
.contrat_nemeton_colonnes_manifeste <- c("path", "categorical", "vmin", "vmax", "palette",
                                         "reverse", "role", "id")

# Objet interne simule par les tests de nemetonmcp (existence seulement).
.contrat_nemeton_internes <- c(".mistral_embed")

# Colonnes lues par nemetonmcp dans les tables rendues.
.contrat_nemeton_colonnes_classement <- c("ug_id", "rank", "species_code", "label", "type",
                                          "suitability", "limiting_factor", "confidence")
.contrat_nemeton_colonnes_traits <- c("code", "frost_winter_min_c", "thermophily")

.contrat_nemeton_noms <- function() names(.contrat_nemeton_fonctions)

test_that("le contrat nemeton compte 18 fonctions, sans doublon", {
  expect_length(.contrat_nemeton_noms(), 18L)
  expect_false(anyDuplicated(.contrat_nemeton_noms()) > 0L)
})

test_that("chaque fonction de nemeton utilisee existe, exportee, avec les memes arguments", {
  exportes <- getNamespaceExports("nemeton")
  for (nom in .contrat_nemeton_noms()) {
    expect_true(nom %in% exportes, info = paste("non exportee ou absente :", nom))
    obj <- getExportedValue("nemeton", nom)
    expect_true(is.function(obj), info = paste("pas une fonction :", nom))
    expect_identical(names(formals(obj)), .contrat_nemeton_fonctions[[nom]],
                     info = paste("signature changee :", nom))
  }
})

test_that("les fonctions utilisees par les tests existent avec les memes arguments", {
  for (nom in names(.contrat_nemeton_fonctions_tests)) {
    expect_true(nom %in% getNamespaceExports("nemeton"), info = paste("non exportee :", nom))
    expect_identical(names(formals(getExportedValue("nemeton", nom))),
                     .contrat_nemeton_fonctions_tests[[nom]], info = paste("signature changee :", nom))
  }
})

test_that("reconfort_cache_manifest() porte les colonnes lues par le rendu des rasters", {
  d <- withr::local_tempdir()
  man <- nemeton::reconfort_cache_manifest(d, zone_id = "z")
  expect_s3_class(man, "data.frame")
  expect_true(all(.contrat_nemeton_colonnes_manifeste %in% names(man)))
})

test_that("les lecteurs du coeur disent la source lue et le repli (nemeton 2026.12.1, mission 124)", {
  # Projet range par source, declare theia, resultats seulement en sen2cor.
  lay <- file.path(withr::local_tempdir(), "cache", "layers")
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 20, ymin = 0, ymax = 20, crs = "EPSG:2154")
  terra::values(r) <- 1:4
  for (x in list(c("fordead_sen2cor", "dieback_mask_20260101T000000.tif"),
                 c("fast_alert_mask_sen2cor", "fast_alert_NDVI_count_a.tif"),
                 c("reconfort_sen2cor", "reconfort_mask_r1.tif"))) {
    dir.create(file.path(lay, x[1], "zone_7"), recursive = TRUE)
    terra::writeRaster(r, file.path(lay, x[1], "zone_7", x[2]))
  }
  writeLines("{}", file.path(lay, ".migration_source_s2.json"))
  withr::local_options(list(nemeton.dossiers_par_source = TRUE))
  lus <- list(
    nemeton::read_fordead_dieback_mask(NULL, zone_id = 7, cache_dir = file.path(lay, "fordead"),
                                       source_s2 = "theia"),
    nemeton::read_fast_alert_mask(NULL, zone_id = 7, run_id = "NDVI_count_a",
                                  cache_dir = file.path(lay, "fast_alert_mask"), source_s2 = "theia"),
    nemeton::reconfort_cache_manifest(file.path(lay, "reconfort"), zone_id = 7, source_s2 = "theia"))
  for (x in lus) {
    expect_false(is.null(x))
    expect_identical(attr(x, "source_s2"), "sen2cor")
    expect_true(attr(x, "source_s2_repli"))
  }
})

test_that("les objets internes simules par les tests existent", {
  ns <- asNamespace("nemeton")
  for (nom in .contrat_nemeton_internes) {
    expect_true(exists(nom, envir = ns, inherits = FALSE), info = paste("objet absent :", nom))
  }
})

test_that("list_indicators() rend des codes d'indicateurs (character) et get_famille_col() une colonne", {
  ind <- nemeton::list_indicators()
  expect_type(ind, "character")
  expect_gt(length(ind), 0L)
  expect_true(all(grepl("^indicateur_", ind)))
  col <- nemeton::get_famille_col("B")
  expect_type(col, "character")
  expect_length(col, 1L)
  expect_true(startsWith(col, "famille_"))
})

test_that("normalize_indicator() rend un vecteur numerique de meme longueur", {
  n <- nemeton::normalize_indicator(nemeton::list_indicators()[1], c(0.2, 0.5), statut = NULL)
  expect_length(n, 2L)
  expect_true(is.numeric(as.numeric(n)))
})

test_that("european_species_tolerances() porte les colonnes lues par le filtre de froid", {
  tol <- nemeton::european_species_tolerances()
  expect_s3_class(tol, "data.frame")
  expect_true(all(.contrat_nemeton_colonnes_traits %in% names(tol)))
})

test_that("regen_rank_species() rend le classement long aux colonnes lues", {
  sq <- function(x) sf::st_polygon(list(rbind(c(x, 6685000), c(x + 100, 6685000), c(x + 100, 6685100),
                                              c(x, 6685100), c(x, 6685000))))
  u <- sf::st_sf(ug_id = c("a", "b"), tmax_moyenne = c(30, 31), d_tmax = c(1, 2),
                 vpd_canicule = c(2, 3), rew_min = c(0.1, 0.3),
                 geometry = sf::st_sfc(sq(843000), sq(843100), crs = 2154))
  rk <- nemeton::regen_rank_species(u, top_n = 2, region = "BFC")
  expect_s3_class(rk, "data.frame")
  expect_true(all(.contrat_nemeton_colonnes_classement %in% names(rk)))
})

test_that("nemetonmcp n'appelle aucune fonction de nemeton hors contrat", {
  dir <- testthat::test_path("..", "..", "R")
  fichiers <- list.files(dir, pattern = "\\.R$", full.names = TRUE)
  # Sous covr, r/R/ ne tient plus de .R ; ailleurs, son absence est un echec.
  skip_if(length(fichiers) == 0L && nzchar(Sys.getenv("R_COVR")),
          "sous covr : tests lances depuis le paquet installe")
  appelles <- unique(unlist(lapply(
    fichiers, function(f) {
      lignes <- readLines(f, encoding = "UTF-8", warn = FALSE)
      lignes <- lignes[!grepl("^\\s*#", lignes)]
      m <- regmatches(lignes, gregexpr("\\bnemeton:::?[A-Za-z_.][A-Za-z0-9_.]*", lignes))
      sub("^nemeton:::?", "", unlist(m))
    })))
  expect_gt(length(appelles), 0L)
  expect_setequal(setdiff(appelles, .contrat_nemeton_noms()), character())
  # Et la table ne garde pas d'objet que le code n'appelle plus.
  expect_setequal(intersect(.contrat_nemeton_noms(), appelles), .contrat_nemeton_noms())
})

test_that("regen_rank_species() ecarte par le froid et expose attr exclus_froid (nemeton 2026.11.32)", {
  sq <- function(x) sf::st_polygon(list(rbind(c(x, 6685000), c(x + 100, 6685000), c(x + 100, 6685100),
                                              c(x, 6685100), c(x, 6685000))))
  u <- sf::st_sf(ug_id = "a", tmax_moyenne = 30, d_tmax = 1, vpd_canicule = 2, rew_min = 0.3,
                 tmin_decennale = -30,
                 geometry = sf::st_sfc(sq(843000), crs = 2154))
  rk <- nemeton::regen_rank_species(u, top_n = 1000L, region = "BFC")
  ex <- attr(rk, "exclus_froid")
  expect_s3_class(ex, "data.frame")
  expect_true(all(c("ug_id", "species_code") %in% names(ex)))
  tol <- nemeton::european_species_tolerances()
  # Aucune essence classee n'est moins rustique que le minimum decennal.
  ok <- rk$species_code[!is.na(rk$rank)]
  expect_true(all(tol$frost_winter_min_c[match(ok, tol$code)] <= -30, na.rm = TRUE))
})
