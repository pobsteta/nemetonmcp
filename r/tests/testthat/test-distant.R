# Connecteur distant : jetons Keycloak (cle RSA de test, sans reseau), liens
# signes, droits par role et routage HTTP. Le protocole MCP est simule.

cle <- openssl::rsa_keygen(2048)
autre_cle <- openssl::rsa_keygen(2048)
jwk <- function(k, kid) {
  j <- jsonlite::fromJSON(jose::write_jwk(k$pubkey), simplifyVector = FALSE)
  c(j, list(kid = kid, use = "sig", alg = "RS256"))
}
jwks <- function(forcer = FALSE) list(jwk(cle, "k1"))

config_test <- function(..., audience = "nemeton-claude") {
  racine <- withr::local_tempdir(.local_envir = parent.frame(2))
  dir.create(file.path(racine, "projets"))
  dir.create(file.path(racine, "vues"))
  c(config_distant(url = "https://nemeton.test", issuer = "https://auth.test/realms/nemeton",
                   audience = audience, secret = "secret-de-test",
                   roles_lecture = c("lecteur", "gestionnaire", "admin"),
                   roles_ecriture = c("gestionnaire", "admin"), ...),
    list(racine_projets = file.path(racine, "projets"), racine_vues = file.path(racine, "vues")))
}

jeton <- function(..., roles = "gestionnaire", k = cle, kid = "k1") {
  claims <- utils::modifyList(list(
    iss = "https://auth.test/realms/nemeton", aud = list("nemeton-claude", "account"),
    sub = "u-123", preferred_username = "demo", exp = as.numeric(Sys.time()) + 300), list(...))
  claims$realm_access <- list(roles = as.list(roles))
  # jose::jwt_claim() n'accepte qu'une audience ; Keycloak en met plusieurs.
  aud <- claims$aud
  claims$aud <- NULL
  claim <- do.call(jose::jwt_claim, claims)
  claim$aud <- aud
  jose::jwt_encode_sig(claim, k, header = list(kid = kid))
}

test_that("le verificateur accepte un jeton valide et rend l'utilisateur", {
  v <- .verificateur_jwt(config_test(), cles = jwks)
  u <- v(jeton())
  expect_equal(u$sub, "u-123")
  expect_equal(u$nom, "demo")
  expect_equal(u$roles, "gestionnaire")
})

test_that("le verificateur refuse signature, emetteur, audience, expiration et forme", {
  v <- .verificateur_jwt(config_test(), cles = jwks)
  refuse <- function(j) expect_error(v(j), class = "nemetonmcp_jeton_refuse")
  refuse(jeton(k = autre_cle))
  refuse(jeton(iss = "https://ailleurs.test/realms/x"))
  refuse(jeton(aud = "account"))
  refuse(jeton(exp = as.numeric(Sys.time()) - 600))
  refuse(jeton(nbf = as.numeric(Sys.time()) + 600))
  refuse(jeton(kid = "inconnue"))
  refuse("pas.un.jeton")
  refuse("deux.parties")
  # alg « none » : jamais accepte.
  entete <- jose::base64url_encode(charToRaw('{"alg":"none","kid":"k1"}'))
  corps <- strsplit(jeton(), ".", fixed = TRUE)[[1]][2]
  refuse(paste(entete, corps, "", sep = "."))
})

test_that("une cle inconnue fait relire le JWKS une fois (rotation)", {
  lectures <- 0
  cles <- function(forcer = FALSE) {
    lectures <<- lectures + 1
    if (forcer) list(jwk(cle, "k1"), jwk(autre_cle, "k2")) else list(jwk(cle, "k1"))
  }
  v <- .verificateur_jwt(config_test(), cles = cles)
  expect_equal(v(jeton(k = autre_cle, kid = "k2"))$sub, "u-123")
  expect_equal(lectures, 2)
})

test_that("les droits suivent les roles", {
  cfg <- config_test()
  expect_setequal(.outils_permis("lecteur", cfg), .OUTILS_LECTURE)
  expect_setequal(.outils_permis("gestionnaire", cfg), c(.OUTILS_LECTURE, .OUTILS_ECRITURE))
  expect_length(.outils_permis(c("offline_access", "uma_authorization"), cfg), 0)
})

test_that("chaque outil du connecteur est classe en lecture ou en ecriture", {
  # Un outil ajoute par nemetonshiny et oublie ici serait refuse a tous a
  # distance : le test le signale au lieu de le laisser passer inapercu.
  noms <- vapply(outils_mcp(), function(o) o@name, "")
  expect_setequal(noms, c(.OUTILS_LECTURE, .OUTILS_ECRITURE))
  expect_true(all(c("appliquer_ugf", "croiser_onf") %in% .OUTILS_ECRITURE))
})

test_that("un lien signe sert son fichier, et seulement lui", {
  cfg <- config_test()
  f <- file.path(cfg$racine_vues, "atlas.geojson")
  writeLines('{"type":"FeatureCollection","features":[]}', f)
  url <- .lien(f, cfg)
  expect_match(url, "^https://nemeton.test/telechargement/[^/]+/atlas.geojson$")
  j <- strsplit(sub("^.*/telechargement/", "", url), "/")[[1]][1]
  expect_equal(.fichier_du_jeton(j, cfg), normalizePath(f))

  # Signature alteree, autre secret, expire, hors racine : refuses.
  p <- strsplit(j, ".", fixed = TRUE)[[1]]
  expect_null(.fichier_du_jeton(paste0(p[1], ".", substr(p[2], 2, 99), "A"), cfg))
  expect_null(.fichier_du_jeton(j, utils::modifyList(cfg, list(secret = "autre"))))
  vieux <- strsplit(sub("^.*/telechargement/", "", .lien(f, cfg, Sys.time() - 7200)), "/")[[1]][1]
  expect_null(.fichier_du_jeton(vieux, cfg))
  dehors <- withr::local_tempfile(fileext = ".txt")
  writeLines("x", dehors)
  expect_error(.lien(dehors, cfg), class = "nemetonmcp_lien_refuse")
  # Un jeton correctement signe qui remonte hors de la racine est refuse.
  charge <- jose::base64url_encode(charToRaw(.json(list(r = 2, f = "../../../etc/passwd", e = 4e9))))
  expect_null(.fichier_du_jeton(paste0(charge, ".", .signer(charge, cfg$secret)), cfg))
  # Le jeton ne montre pas le chemin du serveur.
  expect_false(grepl(basename(cfg$racine_vues), rawToChar(jose::base64url_decode(p[1])), fixed = TRUE))
  expect_null(.fichier_du_jeton("n.importe.quoi", cfg))
})

test_that(".ajouter_urls ajoute un lien par fichier servi sans toucher au reste", {
  cfg <- config_test()
  f <- file.path(cfg$racine_projets, "p1", "exports", "resultats.gpkg")
  dir.create(dirname(f), recursive = TRUE)
  writeBin(as.raw(1:10), f)
  texte <- .json(list(ok = TRUE, projet = "p1", fichier = normalizePath(f),
                      autres = list(absent = "/nulle/part.gpkg")))
  x <- jsonlite::fromJSON(.ajouter_urls(texte, cfg), simplifyVector = FALSE)
  expect_equal(x$fichier, normalizePath(f))
  expect_length(x$urls, 1)
  expect_match(x$urls[[normalizePath(f)]], "/resultats.gpkg$")
  expect_equal(x$urls_expirent_dans_s, 3600)
  # Erreur d'outil ou texte non JSON : inchanges.
  expect_equal(.ajouter_urls('{"ok":false,"erreur":"x"}', cfg), '{"ok":false,"erreur":"x"}')
  expect_equal(.ajouter_urls("texte", cfg), "texte")
})

test_that("le PDF d'un rapport termine recoit son lien dans la reponse d'etat_calcul", {
  # Depuis nemetonshiny 2026.11, generer_rapport rend un job_id ; le chemin du
  # PDF arrive dans etat_calcul (type rapport, statut termine).
  cfg <- config_test()
  f <- file.path(cfg$racine_projets, "p1", "exports", "rapport.pdf")
  dir.create(dirname(f), recursive = TRUE)
  writeBin(as.raw(1:10), f)
  texte <- .json(list(ok = TRUE, projet = "p1", type = "rapport", statut = "termine",
                      job_id = "j1", fichier = normalizePath(f)))
  x <- jsonlite::fromJSON(.ajouter_urls(texte, cfg), simplifyVector = FALSE)
  expect_match(x$urls[[normalizePath(f)]], "/rapport.pdf$")
  # Un job en echec (ok = false) n'a pas de fichier a servir : inchange.
  echec <- .json(list(ok = FALSE, statut = "echec", type = "rapport", code = "erreur"))
  expect_equal(.ajouter_urls(echec, cfg), echec)
})

# ------------------------------------------------------------- routage HTTP

requete <- function(chemin, methode = "GET", corps = NULL, jeton = NULL) {
  brut <- if (is.null(corps)) raw() else charToRaw(.json(corps))
  r <- list(PATH_INFO = chemin, REQUEST_METHOD = methode,
            rook.input = list(read = function(...) brut))
  if (!is.null(jeton)) r$HTTP_AUTHORIZATION <- paste("Bearer", jeton)
  r
}

# Faux mcptools : rend la liste de tous les outils, ou le resultat d'un
# outil qui ecrit un fichier, en notant le dossier de projets vu.
faux_mcp <- function(cfg, vu = new.env()) {
  function(req) {
    m <- jsonlite::fromJSON(rawToChar(req$rook.input$read()), simplifyVector = FALSE)
    vu$projet_dir <- getOption("nemeton.app_options")$project_dir
    vu$vues <- getOption("nemetonmcp.dossier_vues")
    res <- if (identical(m$method, "tools/list")) {
      list(tools = lapply(c(.OUTILS_LECTURE, .OUTILS_ECRITURE, "outil_inconnu"), function(n) list(name = n)))
    } else {
      f <- file.path(cfg$racine_vues, "atlas.geojson")
      writeLines("{}", f)
      list(content = list(list(type = "text", text = .json(list(ok = TRUE, fichier = normalizePath(f))))))
    }
    list(status = 200L, headers = list(`Content-Type` = "application/json"),
         body = .json(list(jsonrpc = "2.0", id = m$id, result = res)))
  }
}

corps_json <- function(r) jsonlite::fromJSON(r$body, simplifyVector = FALSE)

test_that("les metadonnees de ressource protegee pointent vers Keycloak", {
  cfg <- config_test()
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = faux_mcp(cfg))
  for (ch in c("/.well-known/oauth-protected-resource", "/.well-known/oauth-protected-resource/mcp")) {
    r <- app$call(requete(ch))
    expect_equal(r$status, 200L)
    m <- corps_json(r)
    expect_equal(m$resource, "https://nemeton.test/mcp")
    expect_equal(m$authorization_servers[[1]], "https://auth.test/realms/nemeton")
  }
  expect_equal(app$call(requete("/sante"))$status, 200L)
  expect_equal(app$call(requete("/ailleurs"))$status, 404L)
})

test_that("/mcp sans jeton ou avec un mauvais jeton rend 401 et le defi OAuth", {
  cfg <- config_test()
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = faux_mcp(cfg))
  for (j in list(NULL, jeton(k = autre_cle))) {
    r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 1, method = "tools/list"), j))
    expect_equal(r$status, 401L)
    expect_match(r$headers$`WWW-Authenticate`,
                 'resource_metadata="https://nemeton.test/.well-known/oauth-protected-resource"', fixed = TRUE)
  }
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 1, method = "tools/list"),
                        jeton(roles = "offline_access")))
  expect_equal(r$status, 403L)
  expect_match(r$headers$`WWW-Authenticate`, "insufficient_scope")
})

test_that("un lecteur ne voit ni n'appelle les outils d'ecriture", {
  cfg <- config_test()
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = faux_mcp(cfg))
  lecteur <- jeton(roles = "lecteur")
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 2, method = "tools/list"), lecteur))
  noms <- vapply(corps_json(r)$result$tools, `[[`, "", "name")
  expect_setequal(noms, .OUTILS_LECTURE)
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 3, method = "tools/call",
                                             params = list(name = "lancer_calcul", arguments = list(projet = "p"))), lecteur))
  expect_match(corps_json(r)$error$message, "réservé")
  # Un outil inconnu (ajoute un jour par nemetonshiny) est refuse a tous.
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 4, method = "tools/call",
                                             params = list(name = "outil_inconnu")), jeton()))
  expect_false(is.null(corps_json(r)$error))
})

test_that("un appel autorise rend les liens de telechargement, servis ensuite sans jeton", {
  cfg <- config_test()
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = faux_mcp(cfg))
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 5, method = "tools/call",
                                             params = list(name = "vue_atlas", arguments = list(projet = "p"))), jeton()))
  res <- jsonlite::fromJSON(corps_json(r)$result$content[[1]]$text, simplifyVector = FALSE)
  url <- res$urls[[res$fichier]]
  expect_match(url, "^https://nemeton.test/telechargement/")
  d <- app$call(requete(sub("^https://nemeton.test", "", url)))
  expect_equal(d$status, 200L)
  expect_equal(d$headers$`Content-Type`, "application/geo+json")
  expect_equal(rawToChar(d$body), "{}\n")
  expect_equal(app$call(requete("/telechargement/faux.jeton/x"))$status, 404L)
})

test_that("en mode isolation, chaque utilisateur a ses dossiers, restaures apres la requete", {
  cfg <- config_test(isolation = "utilisateur")
  vu <- new.env()
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = faux_mcp(cfg, vu))
  withr::local_options(nemeton.app_options = list(project_dir = "/avant"))
  app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 6, method = "tools/list"), jeton(sub = "a/b c")))
  expect_equal(vu$projet_dir, file.path(cfg$racine_projets, "a_b_c"))
  expect_equal(vu$vues, file.path(cfg$racine_vues, "a_b_c"))
  expect_equal(getOption("nemeton.app_options")$project_dir, "/avant")
  expect_null(getOption("nemetonmcp.dossier_vues"))

  # Mode collectif : rien ne change.
  cfg2 <- config_test()
  app2 <- .app_distant(cfg2, verifier = .verificateur_jwt(cfg2, cles = jwks), transmettre = faux_mcp(cfg2, vu))
  app2$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 7, method = "tools/list"), jeton()))
  expect_equal(vu$projet_dir, "/avant")
})

test_that("sans application servie, url_app rend app_indisponible et le dit dans la liste", {
  withr::local_envvar(NEMETON_MCP_APP_URL = NA, NEMETON_CLAUDE_APP_URL = NA)
  cfg <- config_test()
  expect_equal(cfg$url_app, "")
  appele <- new.env()
  transmettre <- function(req) { appele$oui <- TRUE; faux_mcp(cfg)(req) }
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = transmettre)
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 8, method = "tools/call",
                                             params = list(name = "url_app", arguments = list(projet = "p"))),
                        jeton(roles = "lecteur")))
  expect_equal(r$status, 200L)
  x <- corps_json(r)
  expect_equal(x$id, 8L)
  expect_true(x$result$isError)
  res <- jsonlite::fromJSON(x$result$content[[1]]$text, simplifyVector = FALSE)
  expect_false(res$ok)
  expect_equal(res$code, "app_indisponible")
  expect_match(res$erreur, "nemetonshiny n'est pas servie")
  expect_match(res$action, "nemetonshiny local")
  expect_null(appele$oui)
  # La description de url_app le dit au client.
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 9, method = "tools/list"), jeton(roles = "lecteur")))
  outils <- corps_json(r)$result$tools
  d <- Filter(function(t) identical(t$name, "url_app"), outils)[[1]]$description
  expect_match(d, "app_indisponible")
  expect_null(Filter(function(t) identical(t$name, "vue_atlas"), outils)[[1]]$description)
})

test_that("avec une application servie, url_app rend son URL publique", {
  cfg <- config_test(url_app = "https://app.nemeton.test/")
  expect_equal(cfg$url_app, "https://app.nemeton.test")
  transmettre <- function(req) {
    m <- jsonlite::fromJSON(rawToChar(req$rook.input$read()), simplifyVector = FALSE)
    texte <- .json(list(ok = TRUE, projet = "p", url = "http://127.0.0.1:3838/?project=p&tab=synthesis"))
    list(status = 200L, headers = list(`Content-Type` = "application/json"),
         body = .json(list(jsonrpc = "2.0", id = m$id,
                           result = list(content = list(list(type = "text", text = texte))))))
  }
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = transmettre)
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 10, method = "tools/call",
                                             params = list(name = "url_app", arguments = list(projet = "p"))),
                        jeton(roles = "lecteur")))
  res <- jsonlite::fromJSON(corps_json(r)$result$content[[1]]$text, simplifyVector = FALSE)
  expect_equal(res$url, "https://app.nemeton.test/?project=p&tab=synthesis")
  # Une reponse qui n'est pas un lien passe telle quelle.
  expect_equal(.url_app_publique("pas du json", "https://x"), "pas du json")
})

test_that("la reponse initialize porte l'avertissement de l'ADR 0002", {
  cfg <- config_test()
  transmettre <- function(req) {
    m <- jsonlite::fromJSON(rawToChar(req$rook.input$read()), simplifyVector = FALSE)
    list(status = 200L, headers = list(`Content-Type` = "application/json"),
         body = .json(list(jsonrpc = "2.0", id = m$id,
                           result = list(protocolVersion = "2025-06-18",
                                         serverInfo = list(name = "r-mcptools")))))
  }
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = transmettre)
  r <- app$call(requete("/mcp", "POST", list(jsonrpc = "2.0", id = 1, method = "initialize"),
                        jeton(roles = "lecteur")))
  x <- corps_json(r)
  expect_equal(x$result$instructions, .AVERTISSEMENT_CONNECTEUR)
  expect_match(x$result$instructions, "fournisseur du client IA de l'utilisateur", fixed = TRUE)
  expect_equal(x$result$serverInfo$name, "r-mcptools")
  # Des instructions deja presentes sont gardees, l'avertissement vient apres.
  avec <- .json(list(jsonrpc = "2.0", id = 1, result = list(instructions = "Avant.")))
  expect_equal(jsonlite::fromJSON(.ajouter_avertissement(avec))$result$instructions,
               paste0("Avant.\n\n", .AVERTISSEMENT_CONNECTEUR))
  expect_equal(.ajouter_avertissement("pas du json"), "pas du json")
})

test_that("l'avertissement s'ajoute aussi a une reponse initialize en flux SSE", {
  json <- .json(list(jsonrpc = "2.0", id = 1, result = list(protocolVersion = "2025-06-18")))
  sse <- paste0("event: message\ndata: ", json, "\n\n")
  avec <- .ajouter_avertissement(sse)
  expect_match(avec, "^event: message\ndata: ")
  expect_true(endsWith(avec, "\n\n"))
  donnee <- sub("^data: ", "", strsplit(avec, "\n", fixed = TRUE)[[1]][2])
  expect_equal(jsonlite::fromJSON(donnee)$result$instructions, .AVERTISSEMENT_CONNECTEUR)
  # JSON coupe sur deux lignes data: du meme evenement (recollees par \n).
  coupe <- sub('"result"', '\n"result"', json, fixed = TRUE)
  expect_match(coupe, "\n")
  sse2 <- paste0("event: message\nid: 7\n",
                 paste0("data: ", strsplit(coupe, "\n", fixed = TRUE)[[1]], collapse = "\n"), "\n\n")
  avec2 <- .ajouter_avertissement(sse2)
  l2 <- strsplit(avec2, "\n", fixed = TRUE)[[1]]
  expect_equal(l2[1:2], c("event: message", "id: 7"))
  expect_equal(sum(startsWith(l2, "data:")), 1L)
  expect_equal(jsonlite::fromJSON(sub("^data: ", "", l2[3]))$result$instructions, .AVERTISSEMENT_CONNECTEUR)
  expect_true(endsWith(avec2, "\n\n"))

  # JSON indente sur n lignes, « data: » sans espace, puis un second evenement
  # qui n'est pas une reponse : seul le premier change.
  indente <- jsonlite::toJSON(list(jsonrpc = "2.0", id = 2L, result = list(protocolVersion = "x")),
                              auto_unbox = TRUE, pretty = TRUE)
  n <- length(strsplit(indente, "\n", fixed = TRUE)[[1]])
  expect_gt(n, 3)
  sse3 <- paste0(paste0("data:", strsplit(indente, "\n", fixed = TRUE)[[1]], collapse = "\n"),
                 "\n\nevent: ping\ndata: {}\n\n")
  avec3 <- .ajouter_avertissement(sse3)
  ev <- strsplit(avec3, "\n\n", fixed = TRUE)[[1]]
  expect_equal(length(ev), 2L)
  x3 <- jsonlite::fromJSON(sub("^data: ", "", ev[1]))
  expect_equal(x3$id, 2L)
  expect_equal(x3$result$instructions, .AVERTISSEMENT_CONNECTEUR)
  expect_equal(ev[2], "event: ping\ndata: {}")

  # Forme non reconnue : inchangee, et signalee une fois dans le journal.
  expect_equal(.ajouter_avertissement("event: ping\n\n"), "event: ping\n\n")
  rm(list = ls(.sans_avertissement), envir = .sans_avertissement)
  cfg <- config_test()
  transmettre <- function(req) list(status = 200L, headers = list(), body = "event: ping\n\n")
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = transmettre)
  init <- requete("/mcp", "POST", list(jsonrpc = "2.0", id = 1, method = "initialize"), jeton(roles = "lecteur"))
  expect_warning(app$call(init), class = "nemetonmcp_avertissement_absent")
  expect_no_warning(app$call(init))
})

test_that("une requete en echec ne journalise pas le jeton d'un lien", {
  expect_equal(.masquer_jeton("/telechargement/abc.def/atlas.geojson"), "/telechargement/<jeton>/atlas.geojson")
  expect_equal(.masquer_jeton("/mcp"), "/mcp")
  cfg <- config_test()
  local_mocked_bindings(.servir_fichier = function(jeton, config) stop("boum"))
  app <- .app_distant(cfg, verifier = .verificateur_jwt(cfg, cles = jwks), transmettre = faux_mcp(cfg))
  w <- NULL
  r <- withCallingHandlers(app$call(requete("/telechargement/SECRET123.sig/x.pdf")),
                           warning = function(e) { w <<- conditionMessage(e); invokeRestart("muffleWarning") })
  expect_equal(r$status, 500L)
  expect_match(w, "<jeton>", fixed = TRUE)
  expect_false(grepl("SECRET123", w, fixed = TRUE))
})

test_that("le serveur distant affiche ses avertissements tout de suite (warn = 1)", {
  vu <- new.env()
  local_mocked_bindings(
    .mcptools = function(nom) switch(nom, the = new.env(), set_server_tools = function(...) NULL,
                                     handle_http_request = function(req) NULL),
    outils_mcp = function() list(),
    .ns = function(nom) function() withr::local_tempdir(.local_envir = globalenv()))
  local_mocked_bindings(
    startServer = function(host, port, app) "serveur",
    stopServer = function(s) invisible(),
    service = function(timeoutMs) vu$warn <- getOption("warn"),
    .package = "httpuv")
  withr::local_options(warn = 0, nemetonmcp.journal = "non")
  withr::local_envvar(NEMETON_MCP_VUES_DIR = withr::local_tempdir())
  suppressMessages(serveur_mcp_distant(config = config_test()))
  expect_equal(vu$warn, 1)
  expect_equal(getOption("warn"), 0)
})

test_that("l'avertissement du connecteur est celui de deploiement/avertissement.md", {
  md <- testthat::test_path("..", "..", "..", "deploiement", "avertissement.md")
  skip_if_not(file.exists(md), "deploiement/ absent (paquet construit)")
  l <- readLines(md, encoding = "UTF-8", warn = FALSE)
  bloc <- l[(grep("debut-avertissement-connecteur", l) + 1):(grep("fin-avertissement-connecteur", l) - 1)]
  expect_equal(paste(bloc, collapse = " "), .AVERTISSEMENT_CONNECTEUR)
  # Meme texte dans le realm Keycloak (bandeau et conditions).
  realm <- jsonlite::fromJSON(testthat::test_path("..", "..", "..", "deploiement", "keycloak",
                                                  "realm-nemeton.json"), simplifyVector = FALSE)
  bandeaux <- grep("^<strong>", l, value = TRUE)
  expect_equal(realm$displayNameHtml, bandeaux[1])
  expect_equal(realm$localizationTexts$fr$loginTitleHtml, bandeaux[1])
  expect_equal(realm$localizationTexts$en$loginTitleHtml, bandeaux[2])
  texte_md <- function(debut) {
    i <- utils::tail(grep(debut, l, fixed = TRUE), 1)  # section des conditions, apres les bandeaux
    j <- i + which(startsWith(l[(i + 1):length(l)], "> "))[1]
    k <- j
    while (k + 1 <= length(l) && startsWith(l[k + 1], "> ")) k <- k + 1
    paste(sub("^> ", "", l[j:k]), collapse = " ")
  }
  expect_equal(realm$localizationTexts$fr$termsText, texte_md("**Fran\u00e7ais (`fr`)**"))
  expect_equal(realm$localizationTexts$en$termsText, texte_md("**Anglais (`en`)**"))
  expect_false(isTRUE(realm$registrationAllowed))
})

test_that("le verificateur accepte l'une des audiences listees", {
  v <- .verificateur_jwt(config_test(audience = c("nemeton-mcp", "nemeton-claude")), cles = jwks)
  expect_equal(v(jeton(aud = c("nemeton-mcp", "account")))$sub, "u-123")
  expect_equal(v(jeton(aud = c("nemeton-claude", "account")))$sub, "u-123")
  expect_error(v(jeton(aud = c("ailleurs", "account"))), class = "nemetonmcp_jeton_refuse")
  # Audience par defaut : nemeton-claude seulement.
  withr::local_envvar(NEMETON_MCP_AUDIENCE = NA, NEMETON_CLAUDE_AUDIENCE = NA)
  defaut <- .verificateur_jwt(config_test(audience = .liste_env("AUDIENCE", "nemeton-claude")), cles = jwks)
  expect_error(defaut(jeton(aud = "nemeton-mcp")), class = "nemetonmcp_jeton_refuse")
  expect_equal(defaut(jeton())$sub, "u-123")
})

test_that("les audiences se lisent en liste et ne peuvent pas etre vides", {
  withr::local_envvar(NEMETON_MCP_AUDIENCE = " nemeton-mcp , nemeton-claude ")
  cfg <- config_distant(url = "https://x", issuer = "https://k", secret = "s")
  expect_equal(cfg$audience, c("nemeton-mcp", "nemeton-claude"))
  expect_error(config_distant(url = "https://x", issuer = "https://k", secret = "s", audience = character()),
               class = "nemetonmcp_config")
})

test_that("les anciennes variables NEMETON_CLAUDE_* sont lues a defaut, avec un avertissement", {
  rlang::local_options(rlib_warning_verbosity = "verbose")
  withr::local_envvar(NEMETON_MCP_PORT = NA, NEMETON_CLAUDE_PORT = "9000")
  expect_warning(expect_equal(.env_mcp("PORT", "8765"), "9000"), "NEMETON_MCP_PORT")
  # La nouvelle l'emporte, sans avertissement.
  withr::local_envvar(NEMETON_MCP_PORT = "9100")
  expect_no_warning(expect_equal(.env_mcp("PORT", "8765"), "9100"))
  withr::local_envvar(NEMETON_MCP_PORT = NA, NEMETON_CLAUDE_PORT = NA)
  expect_equal(.env_mcp("PORT", "8765"), "8765")
  # Listes (roles, audiences) comprises.
  withr::local_envvar(NEMETON_MCP_ROLES_ECRITURE = NA, NEMETON_CLAUDE_ROLES_ECRITURE = "chef, admin")
  expect_warning(expect_equal(.liste_env("ROLES_ECRITURE", "x"), c("chef", "admin")))
})

test_that("config_distant exige l'URL et le realm", {
  expect_error(config_distant(url = "", issuer = "x", secret = "s"), class = "nemetonmcp_config")
  expect_error(config_distant(url = "https://x", issuer = "", secret = "s"), class = "nemetonmcp_config")
  expect_equal(config_distant(url = "https://x/", issuer = "https://k/realms/n/", secret = "s")$ressource, "https://x/mcp")
})
