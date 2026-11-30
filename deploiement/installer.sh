#!/usr/bin/env bash
# Installe le connecteur nemeton distant sur un VPS Ubuntu LTS, aux versions
# figees de versions.env. Idempotent : chaque etape verifie ce qui est deja en
# place et ne refait que ce qui manque ou a change. A relancer apres chaque
# changement de versions.env (mise a jour a la main, README).
#
# Usage (en root, depuis une copie du depot sur le VPS) :
#   sudo bash deploiement/installer.sh [chemin/vers/versions.env]
#
# Ce que le script fait :
#   1. depot CRAN d'Ubuntu, R et les bibliotheques systeme (GDAL, GEOS, PROJ...) ;
#   2. chaine Rust dans /opt/rust (foretaccess) ;
#   3. utilisateur systeme nemeton et dossiers /srv/nemeton, /var/lib/nemetonmcp ;
#   4. paquets R figes dans /opt/nemetonmcp/library, verifies a la fin ;
#   5. service systemd nemetonmcp et /etc/nemetonmcp.env (si absent, vide de secret).
# Ce qu'il ne fait pas : ni DNS, ni Caddy, ni Keycloak, ni PostgreSQL, ni
# secret, ni demarrage du service (README, etapes 3 a 8).
set -euo pipefail

ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSIONS="${1:-$ICI/versions.env}"
LIB=/opt/nemetonmcp/library
RUSTUP_HOME=/opt/rust
CARGO_HOME=/opt/rust

dire() { printf '\n== %s\n' "$*"; }
echec() { printf 'ERREUR : %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || echec "a lancer en root (sudo)."
[ -r "$VERSIONS" ] || echec "fichier de versions introuvable : $VERSIONS"
[ -r /etc/os-release ] || echec "/etc/os-release absent : Ubuntu LTS attendu."
# shellcheck source=/dev/null
. /etc/os-release
[ "${ID:-}" = "ubuntu" ] || echec "Ubuntu attendu (trouve : ${ID:-inconnu})."
CODENAME="${VERSION_CODENAME:?}"

# Versions figees : fichier CLE=valeur, lu ligne a ligne (jamais execute).
CLES="NEMETON_VERSION NEMETONSHINY_VERSION NEMETONMCP_VERSION FORETACCESS_VERSION
ALPHAEARTHNEMETON_VERSION MCPTOOLS_VERSION LASR_REF CRAN_SNAPSHOT RUST_TOOLCHAIN"
while IFS= read -r ligne || [ -n "$ligne" ]; do
  case "$ligne" in ''|'#'*) continue ;; esac
  cle="${ligne%%=*}"
  valeur="${ligne#*=}"
  case " $(echo $CLES) " in *" $cle "*) ;; *) echec "cle inconnue dans $VERSIONS : $cle" ;; esac
  printf -v "$cle" '%s' "$valeur"
done < "$VERSIONS"
for v in $CLES; do
  [ -n "${!v:-}" ] || echec "$v vide dans $VERSIONS."
done
CRAN_SNAPSHOT="${CRAN_SNAPSHOT//<codename>/$CODENAME}"

dire "1. R et bibliotheques systeme (Ubuntu $CODENAME)"
export DEBIAN_FRONTEND=noninteractive
CLE_CRAN=/etc/apt/keyrings/cran-ubuntu.asc
LISTE_CRAN=/etc/apt/sources.list.d/cran-ubuntu.list
if [ ! -s "$CLE_CRAN" ]; then
  apt-get update
  apt-get install -y --no-install-recommends ca-certificates curl gnupg
  install -d -m 755 /etc/apt/keyrings
  curl -fsSL https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc -o "$CLE_CRAN"
fi
LIGNE_CRAN="deb [signed-by=$CLE_CRAN] https://cloud.r-project.org/bin/linux/ubuntu $CODENAME-cran40/"
if [ "$(cat "$LISTE_CRAN" 2>/dev/null)" != "$LIGNE_CRAN" ]; then
  echo "$LIGNE_CRAN" > "$LISTE_CRAN"
fi
apt-get update
# Liste du Dockerfile de nemetonshiny, plus la compilation (build-essential,
# gfortran, cmake) et R.
apt-get install -y --no-install-recommends \
  r-base r-base-dev build-essential gfortran cmake pkg-config git curl ca-certificates \
  libgdal-dev libgeos-dev libproj-dev libudunits2-dev libcurl4-openssl-dev libssl-dev \
  libxml2-dev libfontconfig1-dev libfreetype6-dev libharfbuzz-dev libfribidi-dev \
  libpng-dev libtiff-dev libjpeg-dev libsqlite3-dev libuv1-dev libsodium-dev pandoc
R --version | head -1

dire "2. Chaine Rust ($RUST_TOOLCHAIN) dans $RUSTUP_HOME"
export RUSTUP_HOME CARGO_HOME PATH="$CARGO_HOME/bin:$PATH"
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --no-modify-path --profile minimal --default-toolchain "$RUST_TOOLCHAIN"
fi
rustup toolchain install "$RUST_TOOLCHAIN" --profile minimal
rustup default "$RUST_TOOLCHAIN"
rustc --version

dire "3. Utilisateur nemeton et dossiers"
if ! id nemeton >/dev/null 2>&1; then
  useradd --system --home-dir /var/lib/nemetonmcp --shell /usr/sbin/nologin nemeton
fi
install -d -o nemeton -g nemeton -m 750 /srv/nemeton /srv/nemeton/projets /srv/nemeton/vues \
  /srv/nemeton/mcp /srv/nemeton/mcp/jetons
# /var/lib/nemetonmcp est aussi cree par systemd (StateDirectory) ; on le
# prepare ici pour pouvoir verifier les droits avant le premier demarrage.
install -d -o nemeton -g nemeton -m 750 /var/lib/nemetonmcp /var/lib/nemetonmcp/cache \
  /var/lib/nemetonmcp/data /var/lib/nemetonmcp/config /var/lib/nemetonmcp/journal
install -d -m 755 "$LIB"

dire "4. Paquets R figes dans $LIB"
SCRIPT_R="$(mktemp --suffix=.R)"
trap 'rm -f "$SCRIPT_R"' EXIT
cat > "$SCRIPT_R" <<'FIN_R'
lib <- Sys.getenv("LIB")
.libPaths(c(lib, .libPaths()))
v <- function(n) Sys.getenv(n)
# Binaires Ubuntu de Posit Package Manager : l'agent HTTP doit annoncer R et
# la plateforme.
options(repos = c(CRAN = v("CRAN_SNAPSHOT")), Ncpus = max(1L, parallel::detectCores() - 1L),
        HTTPUserAgent = sprintf("R/%s R (%s)", getRversion(),
                                paste(getRversion(), R.version$platform, R.version$arch, R.version$os)))
deja <- function(pkg, version) {
  ok <- requireNamespace(pkg, lib.loc = lib, quietly = TRUE)
  ok && identical(as.character(utils::packageVersion(pkg, lib.loc = lib)), version)
}
if (!requireNamespace("remotes", lib.loc = lib, quietly = TRUE)) install.packages("remotes", lib = lib)
github <- function(ref, pkg, version = NULL) {
  if (!is.null(version) && deja(pkg, version)) {
    message(pkg, " ", version, " : deja en place.")
    return(invisible())
  }
  message(pkg, " : installation de ", ref, ".")
  # upgrade = "never" : les dependances deja installees (en particulier les
  # Remotes en @*release) ne sont pas remplacees par leur derniere release.
  remotes::install_github(ref, lib = lib, upgrade = "never", dependencies = NA,
                          build_vignettes = FALSE, force = TRUE)
}
# Ordre : les dependances d'abord, le coeur, l'application, puis le connecteur.
for (p in "happign") if (!requireNamespace(p, lib.loc = lib, quietly = TRUE)) install.packages(p, lib = lib)
github(paste0("posit-dev/mcptools@v", v("MCPTOOLS_VERSION")), "mcptools", v("MCPTOOLS_VERSION"))
if (!requireNamespace("lasR", lib.loc = lib, quietly = TRUE)) github(v("LASR_REF"), "lasR")
github(paste0("pobsteta/foretaccess@v", v("FORETACCESS_VERSION")), "foretaccess", v("FORETACCESS_VERSION"))
github(paste0("pobsteta/alphaearthnemeton@v", v("ALPHAEARTHNEMETON_VERSION")), "alphaearthnemeton", v("ALPHAEARTHNEMETON_VERSION"))
github(paste0("pobsteta/nemeton@v", v("NEMETON_VERSION")), "nemeton", v("NEMETON_VERSION"))
github(paste0("pobsteta/nemetonshiny@v", v("NEMETONSHINY_VERSION")), "nemetonshiny", v("NEMETONSHINY_VERSION"))
github(paste0("pobsteta/nemetonmcp/r@v", v("NEMETONMCP_VERSION")), "nemetonmcp", v("NEMETONMCP_VERSION"))

# Verification : chaque paquet fige est a sa version, et le connecteur se charge.
attendu <- c(nemeton = v("NEMETON_VERSION"), nemetonshiny = v("NEMETONSHINY_VERSION"),
             nemetonmcp = v("NEMETONMCP_VERSION"), foretaccess = v("FORETACCESS_VERSION"),
             alphaearthnemeton = v("ALPHAEARTHNEMETON_VERSION"), mcptools = v("MCPTOOLS_VERSION"))
trouve <- vapply(names(attendu), function(p) {
  tryCatch(as.character(utils::packageVersion(p, lib.loc = lib)), error = function(e) "absent")
}, "")
print(data.frame(paquet = names(attendu), attendu = unname(attendu), installe = unname(trouve)),
      row.names = FALSE)
if (any(trouve != attendu)) stop("Versions differentes de versions.env : installation a reprendre.")
loadNamespace("nemetonmcp", lib.loc = lib)
message("nemetonmcp se charge : versions conformes.")
FIN_R
chmod 644 "$SCRIPT_R"
LIB="$LIB" CRAN_SNAPSHOT="$CRAN_SNAPSHOT" NEMETON_VERSION="$NEMETON_VERSION" \
  NEMETONSHINY_VERSION="$NEMETONSHINY_VERSION" NEMETONMCP_VERSION="$NEMETONMCP_VERSION" \
  FORETACCESS_VERSION="$FORETACCESS_VERSION" ALPHAEARTHNEMETON_VERSION="$ALPHAEARTHNEMETON_VERSION" \
  MCPTOOLS_VERSION="$MCPTOOLS_VERSION" LASR_REF="$LASR_REF" \
  RUSTUP_HOME="$RUSTUP_HOME" CARGO_HOME="$CARGO_HOME" PATH="$PATH" \
  Rscript --vanilla "$SCRIPT_R"

dire "5. Service systemd et configuration"
install -m 644 "$ICI/nemetonmcp.service" /etc/systemd/system/nemetonmcp.service
if [ ! -e /etc/nemetonmcp.env ]; then
  install -m 600 -o root -g root "$ICI/nemetonmcp.env.exemple" /etc/nemetonmcp.env
  echo "/etc/nemetonmcp.env cree depuis l'exemple : a completer (domaine, secret des liens)."
else
  chmod 600 /etc/nemetonmcp.env
  echo "/etc/nemetonmcp.env existe deja : laisse tel quel (comparer avec nemetonmcp.env.exemple)."
fi
systemctl daemon-reload
systemctl enable nemetonmcp >/dev/null

dire "Fini"
cat <<FIN
Versions installees : nemeton $NEMETON_VERSION, nemetonshiny $NEMETONSHINY_VERSION, nemetonmcp $NEMETONMCP_VERSION.
Le service n'est ni demarre ni redemarre par ce script :
  - premiere installation : completer /etc/nemetonmcp.env, puis  systemctl start nemetonmcp
  - mise a jour           : systemctl restart nemetonmcp
Puis : journalctl -u nemetonmcp -n 20  et  curl -s https://mcp.<domaine>/sante
FIN
