# Verification du connecteur sur le VPS, hors claude.ai : appelle l'outil
# lister_projets avec la configuration du service (README, etapes 7 et
# « Mettre a jour »). Sort en erreur (statut 1) si l'outil echoue.
#   sudo systemd-run --quiet --wait --pipe --uid=nemeton --gid=nemeton \
#     -p EnvironmentFile=/etc/nemetonmcp.env -E R_LIBS=/opt/nemetonmcp/library \
#     Rscript /chemin/vers/deploiement/verifier-projets.R
outils <- nemetonmcp::outils_mcp()
noms <- vapply(outils, function(o) o@name, "")
res <- outils[[which(noms == "lister_projets")]]()
# Un succes est une chaine JSON ; une erreur, un ContentToolResult (isError),
# ou une chaine JSON avec "ok": false.
if (inherits(res, "ellmer::ContentToolResult")) {
  err <- tryCatch(res@error, error = function(e) NULL)
  if (!is.null(err)) {
    cat("ERREUR :", if (inherits(err, "condition")) conditionMessage(err) else as.character(err), "\n")
    quit(status = 1)
  }
  res <- res@value
}
texte <- paste(as.character(res), collapse = "\n")
x <- tryCatch(jsonlite::fromJSON(texte, simplifyVector = FALSE), error = function(e) NULL)
cat(texte, "\n")
if (!is.list(x) || !isTRUE(x$ok)) quit(status = 1)
