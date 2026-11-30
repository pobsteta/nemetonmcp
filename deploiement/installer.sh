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
ALPHAEARTHNEMETON_VERSION MCPTOOLS_VERSION LASR_REF CRAN_SNAPSHOT RUST_TOOLCHAIN
RUSTUP_VERSION RUSTUP_INIT_SHA256"
# Chaque cle exigee vient du fichier, jamais de l'environnement du shell.
for v in $CLES; do unset "$v"; done
CLES_UNE_LIGNE=" ${CLES//$'\n'/ } "
VUES=" "
while IFS= read -r ligne || [ -n "$ligne" ]; do
  case "$ligne" in ''|'#'*) continue ;; esac
  case "$ligne" in *=*) ;; *) echec "ligne sans « = » dans $VERSIONS : $ligne" ;; esac
  cle="${ligne%%=*}"
  valeur="${ligne#*=}"
  case "$CLES_UNE_LIGNE" in *" $cle "*) ;; *) echec "cle inconnue dans $VERSIONS : $cle" ;; esac
  case "$VUES" in *" $cle "*) echec "cle en double dans $VERSIONS : $cle" ;; esac
  VUES="$VUES$cle "
  # Une valeur est un seul mot : ni espace, ni commentaire en fin de ligne.
  case "$valeur" in *[[:space:]]*|*'#'*) echec "$cle : valeur avec espace ou commentaire en fin de ligne." ;; esac
  printf -v "$cle" '%s' "$valeur"
done < "$VERSIONS"
for v in $CLES; do
  [ -n "${!v:-}" ] || echec "$v vide dans $VERSIONS."
done
# Versions figees (decision de Pascal, 2026-11-30) : lasR par tag ou commit,
# Rust par numero de version.
[[ "$LASR_REF" =~ ^r-lidar/lasR@[A-Za-z0-9._-]+$ ]] \
  || echec "LASR_REF doit figer un tag ou un commit : r-lidar/lasR@<tag ou sha> (trouve : $LASR_REF)."
[[ "$RUST_TOOLCHAIN" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || echec "RUST_TOOLCHAIN doit etre une version precise, ex. 1.91.0 (trouve : $RUST_TOOLCHAIN)."
[[ "$CRAN_SNAPSHOT" =~ ^https://.+/[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] \
  || echec "CRAN_SNAPSHOT doit etre en https:// et finir par une date AAAA-MM-JJ (trouve : $CRAN_SNAPSHOT)."
[[ "$RUSTUP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || echec "RUSTUP_VERSION doit etre une version precise (trouve : $RUSTUP_VERSION)."
[[ "$RUSTUP_INIT_SHA256" =~ ^[0-9a-f]{64}$ ]] \
  || echec "RUSTUP_INIT_SHA256 doit etre une empreinte SHA-256 (64 caracteres hexadecimaux)."
CRAN_SNAPSHOT="${CRAN_SNAPSHOT//<codename>/$CODENAME}"

dire "1. R et bibliotheques systeme (Ubuntu $CODENAME)"
export DEBIAN_FRONTEND=noninteractive
CLE_CRAN=/etc/apt/keyrings/cran-ubuntu.asc
LISTE_CRAN=/etc/apt/sources.list.d/cran-ubuntu.list
# Empreinte publiee de la cle du depot CRAN pour Ubuntu (Michael Rutter).
EMPREINTE_CRAN=E298A3A825C0D65DFD57CBB651716619E084DAB9
if ! command -v gpg >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
  apt-get update
  apt-get install -y --no-install-recommends ca-certificates curl gnupg
fi
if [ ! -s "$CLE_CRAN" ]; then
  install -d -m 755 /etc/apt/keyrings
  curl -fsSL https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc -o "$CLE_CRAN.tmp"
  mv "$CLE_CRAN.tmp" "$CLE_CRAN"
fi
# Verifiee a chaque passage, pas seulement au telechargement.
trouvee="$(gpg --show-keys --with-colons "$CLE_CRAN" | awk -F: '/^fpr/ {print $10; exit}')"
if [ "$trouvee" != "$EMPREINTE_CRAN" ]; then
  rm -f "$CLE_CRAN"
  echec "empreinte de la cle CRAN inattendue ($trouvee, attendu $EMPREINTE_CRAN) : cle retiree."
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
# R est retenu a sa version installee : ni apt upgrade ni unattended-upgrades
# ne le changent. Pour monter de version, a la main :
#   apt-mark unhold r-base r-base-core r-base-dev r-recommended
#   apt-get install r-base r-base-dev, relancer ce script, puis apt-mark hold.
# Les paquets R compiles pour l'ancienne version sont alors a reinstaller.
apt-mark hold r-base r-base-core r-base-dev r-recommended >/dev/null
R --version | head -1

dire "2. Chaine Rust ($RUST_TOOLCHAIN) dans $RUSTUP_HOME"
export RUSTUP_HOME CARGO_HOME PATH="$CARGO_HOME/bin:$PATH"
if ! command -v rustup >/dev/null 2>&1; then
  # rustup-init a sa version figee, verifie contre l'empreinte inscrite dans
  # versions.env (relevee a l'avance), pas contre un fichier du meme serveur ;
  # jamais de « curl | sh ». L'empreinte vaut pour x86_64 (VPS KVM).
  [ "$(uname -m)" = x86_64 ] \
    || echec "architecture $(uname -m) : RUSTUP_INIT_SHA256 ne vaut que pour x86_64."
  TMP_RUST="$(mktemp -d)"
  trap 'rm -rf "$TMP_RUST" "${SCRIPT_R:-}"' EXIT
  URL_RUST="https://static.rust-lang.org/rustup/archive/$RUSTUP_VERSION/x86_64-unknown-linux-gnu/rustup-init"
  curl --proto '=https' --tlsv1.2 -fsSL "$URL_RUST" -o "$TMP_RUST/rustup-init"
  (cd "$TMP_RUST" && echo "$RUSTUP_INIT_SHA256  rustup-init" | sha256sum -c --quiet) \
    || echec "empreinte de rustup-init $RUSTUP_VERSION differente de versions.env : installation arretee."
  chmod 755 "$TMP_RUST/rustup-init"
  "$TMP_RUST/rustup-init" -y --no-modify-path --profile minimal --default-toolchain "$RUST_TOOLCHAIN"
  rm -rf "$TMP_RUST"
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
trap 'rm -rf "${TMP_RUST:-}" "$SCRIPT_R"' EXIT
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
# lasR : reinstalle quand LASR_REF change (reference gardee a cote).
trace_lasr <- file.path(lib, ".lasr_ref")
if (!requireNamespace("lasR", lib.loc = lib, quietly = TRUE) ||
    !identical(tryCatch(readLines(trace_lasr), error = function(e) ""), v("LASR_REF"))) {
  github(v("LASR_REF"), "lasR")
  writeLines(v("LASR_REF"), trace_lasr)
}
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
# Pas de `systemctl enable` ici : le service ne s'active qu'une fois
# /etc/nemetonmcp.env rempli (README, etape 6.3).

dire "Fini"
cat <<FIN
Versions installees : nemeton $NEMETON_VERSION, nemetonshiny $NEMETONSHINY_VERSION, nemetonmcp $NEMETONMCP_VERSION.
Le service n'est ni demarre ni redemarre par ce script :
  - premiere installation : completer /etc/nemetonmcp.env, puis  systemctl enable --now nemetonmcp
  - mise a jour           : systemctl restart nemetonmcp
Puis : journalctl -u nemetonmcp -n 20  et  curl -s https://mcp.<domaine>/sante
FIN
