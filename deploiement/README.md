# Déployer le connecteur nemeton sur le VPS Hostinger

Pas-à-pas pour Pascal (mission 125 de `nemetonplateforme`, ADR 0002). Chaque étape se
termine par une **vérification** : on ne passe à la suivante que si elle est bonne.

Ce que ce dossier contient :

| Fichier | Rôle |
|---|---|
| `installer.sh` | installe R, Rust et les paquets R **aux versions figées**, le service systemd ; idempotent |
| `versions.env` | les versions figées, lues par `installer.sh` |
| `nemetonmcp.service` | service systemd du connecteur |
| `nemetonmcp.env.exemple` | configuration du connecteur, **sans secret** |
| `Caddyfile` | HTTPS pour `mcp.<domaine>` et `auth.<domaine>` |
| `keycloak/keycloak.conf.exemple`, `keycloak/keycloak.service` | Keycloak de production |
| `keycloak/realm-nemeton.json` | realm `nemeton` neuf : rôles, inscription fermée, avertissement |
| `keycloak/client-nemeton-claude.json` | client OAuth de claude.ai |
| `avertissement.md` | textes de l'avertissement de l'ADR 0002 (page de connexion, connecteur) |
| `verifier-projets.R` | appelle `lister_projets` sur le VPS, avec la configuration du service |
| `poser-secret.sh` | pose la clé des liens dans `/etc/nemetonmcp.env` sans l'afficher |
| `sauvegarde/sauvegarde.env.exemple` | gabarit de la sauvegarde externe, sans secret |

Les décisions appliquées (Pascal, 2026-11-30) : petit VPS sous Ubuntu LTS ; domaine
dédié à acheter ; Keycloak sur le même VPS avec PostgreSQL, realm `nemeton` neuf ;
systemd et Caddy ; un seul projet réel copié depuis le PC ; lecture seule, sans calcul ;
Pascal seul, mode `collectif` ; versions figées, mises à jour à la main ; alerte sur le
téléphone ; sauvegarde vers un stockage objet européen chiffré ; **Pascal exécute
lui-même chaque commande**.

Conventions :

- `<domaine>` est le domaine acheté à l'étape 2 (par exemple `exemple.fr`), `<ip>`
  l'adresse IPv4 du VPS, `<ipv6>` son adresse IPv6.
- Les commandes `sudo …` se tapent sur le VPS, les commandes `pc$ …` sur le PC.
- **Aucun secret** ne s'écrit dans un dépôt ni dans une conversation avec l'IA : mots de
  passe, secret du client, clé des liens et clés de sauvegarde vont dans un gestionnaire
  de mots de passe et dans les fichiers en droits 600 du VPS.

---

## 1. Commander le VPS

Chez Hostinger : un VPS **KVM 2** (ou KVM 4 pour de la marge), centre de données en
Europe (France de préférence), système **Ubuntu 24.04 LTS** sans panneau, avec ta clé
SSH publique (`pc$ cat ~/.ssh/id_ed25519.pub` ; à défaut, `pc$ ssh-keygen -t ed25519`).
Note l'IPv4 et l'IPv6 que donne le panneau Hostinger.

> KVM 8 n'est utile que le jour où les calculs viennent sur le VPS : on mesurera avant
> d'agrandir.

**Vérification**

```bash
pc$ ssh root@<ip> 'lsb_release -ds; nproc; free -h | head -2; df -h /'
```

On lit `Ubuntu 24.04… LTS`, 2 (ou 4) processeurs, la mémoire et le disque de l'offre.

## 2. Acheter le domaine et poser le DNS

Achète un domaine dédié (chez Hostinger ou ailleurs). Dans sa zone DNS, quatre
enregistrements :

| Nom | Type | Valeur |
|---|---|---|
| `mcp` | A | `<ip>` |
| `mcp` | AAAA | `<ipv6>` |
| `auth` | A | `<ip>` |
| `auth` | AAAA | `<ipv6>` |

Pas d'IPv6 sur le VPS : omettre les AAAA (un AAAA faux casse Let's Encrypt).

**Vérification** (la propagation peut prendre de quelques minutes à quelques heures)

```bash
pc$ dig +short mcp.<domaine> A; dig +short auth.<domaine> A       # rend <ip> deux fois
pc$ dig +short mcp.<domaine> AAAA; dig +short auth.<domaine> AAAA # rend <ipv6>
```

## 3. Sécuriser le système de base

```bash
pc$ ssh root@<ip>
# Mises à jour, puis mises à jour de sécurité automatiques
apt update && apt full-upgrade -y
apt install -y unattended-upgrades ufw
dpkg-reconfigure -plow unattended-upgrades        # répondre « Oui »
# Ton compte d'administration (sudo), avec la même clé SSH
adduser pascal                                     # mot de passe pour sudo
usermod -aG sudo pascal
install -d -m 700 -o pascal -g pascal /home/pascal/.ssh
install -m 600 -o pascal -g pascal /root/.ssh/authorized_keys /home/pascal/.ssh/authorized_keys
# Pare-feu : SSH, HTTP et HTTPS seulement
ufw allow OpenSSH && ufw allow 80/tcp && ufw allow 443/tcp
ufw --force enable
timedatectl set-timezone Europe/Paris
```

Dans un **second terminal**, vérifie que `pc$ ssh pascal@<ip>` puis `sudo -v` marchent.
Alors seulement, ferme l'accès par mot de passe et l'accès root :

```bash
# sshd garde la PREMIÈRE valeur lue, et les fichiers se lisent par ordre de nom :
# « 00- » passe avant le 50-cloud-init.conf d'Hostinger, qui peut contenir
# « PasswordAuthentication yes ».
sudo tee /etc/ssh/sshd_config.d/00-nemeton.conf >/dev/null <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
sudo sshd -t && sudo systemctl reload ssh
```

**Vérification**

```bash
sudo ufw status            # seulement 22 (OpenSSH), 80 et 443
sudo sshd -T | grep -Ei '^(passwordauthentication|kbdinteractiveauthentication|permitrootlogin) '
# passwordauthentication no / kbdinteractiveauthentication no / permitrootlogin no
pc$ ssh -o PubkeyAuthentication=no pascal@<ip>   # « Permission denied (publickey) »
pc$ ssh root@<ip>                                # refusé
```

## 4. Installer PostgreSQL et Keycloak

Keycloak tourne en **mode production** (`start`, jamais `start-dev`), n'écoute qu'en
local, derrière Caddy. Sa console d'administration n'est **pas** ouverte sur Internet :
on y va par un tunnel SSH.

### 4.1 PostgreSQL et Java

```bash
sudo apt install -y postgresql openjdk-21-jre-headless unzip
sudo -u postgres createuser --pwprompt keycloak     # tape le mot de passe de la base (gestionnaire de mots de passe)
sudo -u postgres createdb --owner keycloak keycloak
```

**Vérification** : `sudo -u postgres psql -c '\l keycloak'` montre la base, propriétaire
`keycloak`.

### 4.2 Keycloak

Prends la dernière version stable sur <https://www.keycloak.org/downloads> (archive
« Distribution powered by Quarkus ») et note-la au journal du pilotage : c'est la version
figée de Keycloak.

```bash
KC=<version>        # par exemple 26.x.y, lue sur keycloak.org
cd /tmp
curl -fLO https://github.com/keycloak/keycloak/releases/download/$KC/keycloak-$KC.tar.gz
curl -fLO https://github.com/keycloak/keycloak/releases/download/$KC/keycloak-$KC.tar.gz.sha1
echo "$(cat keycloak-$KC.tar.gz.sha1)  keycloak-$KC.tar.gz" | sha1sum -c   # « OK »
sudo useradd --system --home-dir /opt/keycloak --shell /usr/sbin/nologin keycloak
sudo tar -xzf keycloak-$KC.tar.gz -C /opt --no-same-owner      # fichiers à root
sudo ln -sfn /opt/keycloak-$KC /opt/keycloak
# Keycloak n'écrit que dans data/ et lib/quarkus/ (keycloak.service, ReadWritePaths) :
sudo install -d -o keycloak -g keycloak -m 750 /opt/keycloak-$KC/data
sudo chown -R keycloak:keycloak /opt/keycloak-$KC/lib/quarkus
```

Configuration, depuis une copie du dépôt nemetonmcp sur le VPS, à la version de
`NEMETONMCP_VERSION` (`git clone --branch v<version> https://github.com/pobsteta/nemetonmcp
~/nemetonmcp`). Ce dossier `deploiement/` n'existe sous cette forme qu'à partir de la
release qui suit la fusion de la mission 125 (après 2026.11.14) :

```bash
cd ~/nemetonmcp/deploiement
sed 's/<domaine>/'"<domaine>"'/g' keycloak/keycloak.conf.exemple \
  | sudo install -m 640 -o root -g keycloak /dev/stdin /opt/keycloak/conf/keycloak.conf
sudoedit /opt/keycloak/conf/keycloak.conf          # db-password= : le mot de passe de 4.1
sudo -u keycloak /opt/keycloak/bin/kc.sh build      # fige la configuration de construction
sudo install -m 644 keycloak/keycloak.service /etc/systemd/system/keycloak.service
```

Premier administrateur, **temporaire** (Keycloak 26 : commande `bootstrap-admin` ; la
vérifier avec `kc.sh bootstrap-admin user --help` sur la version installée) :

```bash
sudo -u keycloak /opt/keycloak/bin/kc.sh bootstrap-admin user --username admin-temporaire --optimized
# il demande un mot de passe : en prendre un jetable
sudo systemctl daemon-reload && sudo systemctl enable --now keycloak
```

**Vérification**

```bash
systemctl is-active keycloak                                  # active
curl -s http://127.0.0.1:9000/health/ready                    # "status": "UP"
sudo ss -ltnp | grep java      # 127.0.0.1:8080 et 127.0.0.1:9000, jamais 0.0.0.0 ni [::]
```

Keycloak 26 n'a pas d'option pour l'adresse du port de gestion (9000) : il prend celle
de `http-host`, ici `127.0.0.1`. La ligne `ss` le vérifie ; si 9000 écoutait sur toutes
les adresses, le pare-feu (étape 3) le bloquerait quand même.

### 4.3 Administrateur permanent, avec double authentification

Tunnel SSH depuis le PC, puis la console dans le navigateur du PC :

```bash
pc$ ssh -N -L 8080:127.0.0.1:8080 pascal@<ip>
# navigateur : http://127.0.0.1:8080/admin/  → se connecter avec admin-temporaire
```

Dans le realm **master** :

1. *Users → Add user* : ton administrateur permanent (par exemple `pascal-admin`) ;
   *Credentials → Set password* (non temporaire) ; *Role mapping → Assign role* : `admin`
   (rôle du realm master).
2. *Required user actions* de ce compte : **Configure OTP** (2FA obligatoire pour
   l'administration).
3. Se déconnecter, se reconnecter avec `pascal-admin` : Keycloak fait scanner le code
   OTP (FreeOTP, Aegis…).
4. Supprimer `admin-temporaire` (*Users → admin-temporaire → Delete*).

**Vérification** : la connexion de `pascal-admin` demande le code OTP ; `admin-temporaire`
n'existe plus.

### 4.4 Le realm `nemeton`, neuf

Toujours dans la console, par le tunnel :

1. *Create realm → Resource file* : `deploiement/keycloak/realm-nemeton.json` → *Create*.
   Il porte les rôles `lecteur`, `gestionnaire`, `admin`, l'inscription **fermée**,
   la protection contre les essais de mots de passe, la politique de mot de passe et les
   textes de l'avertissement. Il n'a **aucun compte** : on n'importe jamais le realm de
   développement de nemetonshiny (comptes de démonstration).
2. *Realm settings → User registration → Default roles → Assign role* : `lecteur`. Tout
   compte créé est lecteur au départ ; personne n'a de rôle d'écriture.
3. *Authentication → Required actions* : **Terms and Conditions** sur *On* et
   *Set as default action* sur *On*. À sa première connexion, chacun lit et accepte
   l'avertissement de l'ADR 0002.
4. *Realm settings → Localization → Realm overrides* : vérifier, en `fr` et en `en`, les
   clés `loginTitleHtml` (bandeau), `termsTitle` et `termsText` (textes d'`avertissement.md`). S'il en manque, les
   ajouter à la main depuis `avertissement.md`.
5. *Clients → Import client* : `deploiement/keycloak/client-nemeton-claude.json` →
   *Save*. Puis *Credentials → Regenerate* : copie le **secret du client** dans ton
   gestionnaire de mots de passe (il servira à l'étape 9, nulle part ailleurs).

**Vérification**

```bash
curl -s http://127.0.0.1:8080/realms/nemeton/.well-known/openid-configuration \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["issuer"]); print(d["jwks_uri"])'
# https://auth.<domaine>/realms/nemeton
# https://auth.<domaine>/realms/nemeton/protocol/openid-connect/certs
```

## 5. Installer Caddy

Dépôt officiel de Caddy (<https://caddyserver.com/docs/install#debian-ubuntu-raspbian>) :

```bash
sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' \
  | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' \
  | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo apt update && sudo apt install -y caddy
cd ~/nemetonmcp/deploiement
sed 's/<domaine>/'"<domaine>"'/g' Caddyfile | sudo tee /etc/caddy/Caddyfile >/dev/null
sudo caddy validate --config /etc/caddy/Caddyfile && sudo systemctl reload caddy
```

**Vérification** (depuis le PC : c'est le chemin public)

```bash
pc$ curl -s https://auth.<domaine>/realms/nemeton/.well-known/openid-configuration | head -c 120
# {"issuer":"https://auth.<domaine>/realms/nemeton",...
pc$ curl -s -o /dev/null -w '%{http_code}\n' https://auth.<domaine>/admin/          # 404
pc$ curl -s -o /dev/null -w '%{http_code}\n' https://auth.<domaine>/realms/master/  # 404
pc$ curl -sv https://auth.<domaine>/ 2>&1 | grep -i 'issuer:'                        # Let's Encrypt
```

`mcp.<domaine>` répond 502 tant que le connecteur ne tourne pas (étape 6) : c'est normal.

À savoir : le `Caddyfile` n'écrit pas de journal d'accès (il contiendrait les liens de
téléchargement signés). Mais quand le connecteur ne répond pas, Caddy consigne l'erreur
de `reverse_proxy` avec l'URI demandée dans `journalctl -u caddy`, jeton de lien compris.
Ce jeton meurt au plus une heure après sa création ; ce journal n'est lisible que par
root et le groupe `adm` : n'y ajouter personne, et ne pas le copier hors du VPS.

## 6. Lancer `installer.sh`

**Relis le script avant de le lancer** (`less ~/nemetonmcp/deploiement/installer.sh`) : il
installe R et les bibliothèques système, Rust dans `/opt/rust`, l'utilisateur `nemeton`,
les dossiers `/srv/nemeton` et `/var/lib/nemetonmcp`, les paquets R figés dans
`/opt/nemetonmcp/library`, le service `nemetonmcp`. Il ne touche ni au DNS, ni à Caddy,
ni à Keycloak, ne pose aucun secret et ne démarre pas le service.

1. Les versions : on garde une copie **hors du dépôt**, qui fait foi sur le VPS.

   ```bash
   sudo install -m 644 ~/nemetonmcp/deploiement/versions.env /etc/nemetonmcp-versions.env
   sudoedit /etc/nemetonmcp-versions.env
   ```

   À changer avant la première installation :
   - `NEMETONMCP_VERSION` : la porter à la **release qui contient les corrections de la
     mission 125** (la première après 2026.11.14 ; une version se publie par la PR qui la pose, pas à
     chaque fusion).
     2026.11.14 n'a ni le journal signalé, ni `url_app` neutralisé, ni l'avertissement ;
   - `LASR_REF` : lasR n'a **aucun tag**, on fige un commit. La valeur livrée a été
     relevée le 2026-11-30 ; pour la renouveler,
     `git ls-remote https://github.com/r-lidar/lasR HEAD`, puis
     `LASR_REF=r-lidar/lasR@<sha>`.

   `installer.sh` refuse une référence lasR sans `@tag` ou `@sha`, un Rust qui ne serait
   pas une version précise, une clé en double et un commentaire en fin de ligne.

2. L'installation (longue la première fois : compilation de Rust, GDAL, foretaccess) :

   ```bash
   sudo bash ~/nemetonmcp/deploiement/installer.sh /etc/nemetonmcp-versions.env
   ```

   Elle finit par un tableau `paquet / attendu / installe` identique colonne à colonne et
   « nemetonmcp se charge : versions conformes ». Relancer le script ne refait que ce
   qui manque. Il vérifie l'empreinte de la clé du dépôt CRAN, et celle de `rustup-init`
   contre la valeur `RUSTUP_INIT_SHA256` inscrite dans `versions.env` (relevée à
   l'avance, pas relue sur le serveur qui sert le fichier),
   et **retient R** à sa version (`apt-mark hold`) : ni `apt upgrade` ni les mises à jour
   automatiques n'y touchent. `apt-mark showhold` les liste ; monter R est une décision,
   décrite en tête de la section R d'`installer.sh`.

3. La configuration : `installer.sh` a copié l'exemple en `/etc/nemetonmcp.env` (600,
   root). Remplace `<domaine>` et pose la clé des liens, tirée sur le VPS :

   ```bash
   sudo sed -i 's/<domaine>/'"<domaine>"'/g' /etc/nemetonmcp.env
   # Clé des liens écrite dans le fichier sans s'afficher ni passer en argument
   # d'une commande (donc invisible dans ps) : script deploiement/poser-secret.sh.
   sudo bash ~/nemetonmcp/deploiement/poser-secret.sh /etc/nemetonmcp.env
   sudo grep -c '^NEMETON_MCP_SECRET=[0-9a-f]\{64\}$' /etc/nemetonmcp.env     # 1
   sudo grep -c '<domaine>' /etc/nemetonmcp.env                              # 0
   sudo systemctl enable --now nemetonmcp
   ```

   Le service n'est activé qu'ici, une fois le fichier rempli : `installer.sh` ne
   l'active pas.

   `NEMETON_MCP_APP_URL` reste vide (nemetonshiny n'est pas servi : `url_app` répond
   `app_indisponible`). Les variables du corpus (`NEMETON_KNOWLEDGE_DB_URL`…) restent
   vides : `chercher_connaissances` répond `connaissances_indisponibles`.

**Vérification**

```bash
systemctl is-active nemetonmcp                      # active
sudo journalctl -u nemetonmcp -n 20 --no-pager
# Connecteur nemeton distant : https://mcp.<domaine>/mcp
# Application nemetonshiny non servie : url_app rend app_indisponible.
# Journal des durées : /var/lib/nemetonmcp/journal/outils.jsonl.
# … et aucun avertissement « Journal des durées impossible à écrire »
# (les avertissements du service s'affichent tout de suite dans ce journal).
pc$ curl -s https://mcp.<domaine>/sante              # {"ok":true}
```

**Limite connue, à garder en tête.** Les calculs détachés (`lancer_calcul`…) resteraient
dans le groupe de contrôle du service : un `systemctl restart nemetonmcp` les tuerait.
Sans calcul sur le VPS (décision du 2026-11-30), c'est sans effet ; le jour où les calculs
y viennent, voir la ligne `KillMode=process` commentée dans `nemetonmcp.service`.

## 7. Copier un seul projet réel depuis le PC

Un projet **déjà calculé dans nemetonshiny** (indicateurs, rasters) : sans ses sorties,
les vues seraient vides. Ferme nemetonshiny sur le PC avant la copie (verrou d'édition).

```bash
pc$ Rscript -e 'cat(nemetonshiny:::get_default_project_dir(), "\n")'   # dossier des projets du PC
pc$ ls <dossier>                                                         # repérer l'identifiant <id>
pc$ rsync -a --info=progress2 <dossier>/<id> pascal@<ip>:/tmp/
```

```bash
sudo mv /tmp/<id> /srv/nemeton/projets/
sudo chown -R nemeton:nemeton /srv/nemeton/projets/<id>
```

**Vérification** : le projet se liste avec la configuration du service.

```bash
sudo systemd-run --quiet --wait --pipe --uid=nemeton --gid=nemeton \
  -p EnvironmentFile=/etc/nemetonmcp.env -E R_LIBS=/opt/nemetonmcp/library \
  Rscript ~/nemetonmcp/deploiement/verifier-projets.R; echo "statut $?"
# {"ok":true, … le projet <id> …}
# statut 0   (statut 1 et « ERREUR : … » si l'outil échoue)
```

Le `~` est développé par ton shell (`/home/pascal/…`) : l'utilisateur `nemeton` doit
pouvoir lire ce fichier ; sinon, le copier d'abord dans `/tmp`.

## 8. Créer ton compte

Dans la console Keycloak (tunnel de l'étape 4.3), realm **nemeton** :

1. *Users → Add user* : nom d'utilisateur, courriel, prénom, nom → *Create*.
2. *Credentials → Set password* : un mot de passe fort (12 caractères au moins),
   *Temporary* sur *Off*.
3. *Role mapping* : `default-roles-nemeton` est là, qui porte `lecteur` ; **aucun**
   rôle `gestionnaire` ni `admin` (lecture seule au départ).
4. Recommandé : *Required user actions → Configure OTP* (2FA aussi pour ce compte).

**Vérification** : dans une fenêtre privée, `https://auth.<domaine>/realms/nemeton/account`.
La page de connexion montre le bandeau « Les données de projet lues par l'IA passent chez
le fournisseur de votre client IA. » ; après le mot de passe, Keycloak présente
« Vos données et votre client IA » à accepter ; on arrive sur la page du compte.

## 9. Remplacer le connecteur dans claude.ai

1. claude.ai, *Réglages → Connecteurs* : **retirer** l'ancien connecteur « nemeton »
   (il pointe vers le tunnel `trycloudflare` mort depuis octobre).
2. *Ajouter un connecteur personnalisé* : nom **`nemeton`** (les vues résolvent ce nom),
   URL `https://mcp.<domaine>/mcp`. Dans les réglages avancés : identifiant du client
   OAuth `nemeton-claude`, secret du client (étape 4.4, depuis le gestionnaire de mots
   de passe).
3. *Se connecter* : la page de connexion Keycloak s'ouvre ; connecte-toi avec ton compte
   (étape 8) ; retour à claude.ai.

**Vérification**

- Le connecteur est « connecté ». Dans une conversation : « liste mes projets nemeton » →
  `lister_projets` rend le projet copié.
- **L'avertissement du connecteur arrive bien**, par le vrai `initialize` que claude.ai
  fait à la connexion : demander à Claude « quelles instructions t'a données le connecteur
  nemeton ? » ; il cite « les données de projet que ce connecteur rend à l'IA passent
  chez le fournisseur du client IA de l'utilisateur ». Côté VPS, le journal ne doit pas
  signaler de réponse sans avertissement :

  ```bash
  sudo journalctl -u nemetonmcp --since today | grep -c "sans l'avertissement de l'ADR 0002"   # 0
  ```

  S'il y est, la réponse de mcptools a une forme que le connecteur ne sait pas compléter
  (rien n'est cassé, mais l'avertissement manque) : le signaler à l'orchestrateur.
- Les outils d'écriture (`lancer_calcul`, `creer_projet`…) **n'apparaissent pas** : ton
  compte est lecteur.
- Mission 125, point 4 : ouvrir l'Atlas sur ce projet **depuis le web**, puis **depuis
  l'app desktop Linux**, et essayer Claude Code (`claude mcp add --transport http nemeton
  https://mcp.<domaine>/mcp`). Noter chaque résultat tel quel, échec compris : Claude Code
  et l'app desktop Linux ne sont pas documentés pour ce connecteur.

## 10. Les contrôles publics

Sans secret ; l'orchestrateur peut les relancer lui-même avec l'URL publique.

```bash
pc$ curl -s https://mcp.<domaine>/sante
# {"ok":true}
pc$ curl -s https://mcp.<domaine>/.well-known/oauth-protected-resource
# {"resource":"https://mcp.<domaine>/mcp","authorization_servers":["https://auth.<domaine>/realms/nemeton"],…}
pc$ curl -si -X POST https://mcp.<domaine>/mcp | grep -iE '^HTTP|^www-authenticate'
# HTTP/2 401
# www-authenticate: Bearer resource_metadata="https://mcp.<domaine>/.well-known/oauth-protected-resource", …
pc$ curl -s -o /dev/null -w '%{http_code}\n' https://mcp.<domaine>/telechargement/faux/x   # 404
```

## 11. Surveillance : une alerte sur ton téléphone

Procédure, à mettre en place par toi. Outil : **ntfy** (libre ; application Android et
iOS ; serveur public `ntfy.sh` ou auto-hébergé).

1. Choisis un **sujet impossible à deviner** (un sujet ntfy public est lisible par qui
   connaît son nom) : `pc$ echo nemeton-$(openssl rand -hex 8)`. Garde-le dans ton
   gestionnaire de mots de passe ; il ne va dans aucun dépôt.
2. Sur le téléphone : application ntfy → *S'abonner* → ce sujet.
3. La sonde tourne **hors du VPS** (une sonde sur le VPS ne voit pas le VPS tomber) : sur
   le PC, ou mieux sur une autre machine allumée en permanence. Toutes les 5 minutes :

   ```bash
   pc$ crontab -e
   */5 * * * * curl -fsS --max-time 20 https://mcp.<domaine>/sante >/dev/null || curl -fsS -H "Priority: high" -d "nemeton : /sante ne répond pas" https://ntfy.sh/<sujet> >/dev/null
   ```

   Tant que la panne dure, une alerte arrive toutes les 5 minutes : c'est voulu.
4. Sur le VPS, une sonde du disque (le disque plein arrête tout), chaque heure :

   ```bash
   sudo crontab -e
   0 * * * * [ "$(df --output=pcent / | tail -1 | tr -dc 0-9)" -lt 85 ] || curl -fsS -d "nemeton : disque du VPS à plus de 85 \%" https://ntfy.sh/<sujet> >/dev/null
   ```

   Dans une crontab, `%` est un caractère spécial (il coupe la commande) : il s'écrit `\%`.

Le certificat se renouvelle seul (Caddy) ; si le renouvellement échouait, `/sante`
cesserait de répondre en HTTPS et la sonde le dirait.

**Vérification**

- Sonde du service : `sudo systemctl stop nemetonmcp` → l'alerte arrive en moins de 5
  minutes → `sudo systemctl start nemetonmcp`.
- Sonde du disque : la même commande avec un seuil de 0, lancée à la main (hors crontab,
  donc sans barre devant `%`) ; l'alerte doit arriver tout de suite. Puis le contrôle de
  l'échappement dans la crontab :

  ```bash
  [ "$(df --output=pcent / | tail -1 | tr -dc 0-9)" -lt 0 ] || curl -fsS -d "nemeton : essai de la sonde disque" https://ntfy.sh/<sujet> >/dev/null
  sudo crontab -l | grep -cF '85 \%'      # 1
  ```

## 12. Sauvegarde externe

**Reste à décider par Pascal** : le fournisseur de stockage objet européen, la fréquence et
la procédure de restauration complète. Le gabarit `sauvegarde/sauvegarde.env.exemple`
(sans secret) propose **restic** (libre, chiffrement sur le VPS avant l'envoi). Périmètre
proposé : `/srv/nemeton`, `/etc/nemetonmcp.env`, `/etc/caddy/Caddyfile`,
`/opt/keycloak/conf/keycloak.conf` et un vidage de la base Keycloak.

Une fois le fournisseur choisi :

```bash
sudo apt install -y restic
sudo install -m 600 ~/nemetonmcp/deploiement/sauvegarde/sauvegarde.env.exemple /etc/nemeton-sauvegarde.env
sudoedit /etc/nemeton-sauvegarde.env                       # dépôt et clés du fournisseur
openssl rand -base64 32 | sudo install -m 600 /dev/stdin /root/.nemeton-sauvegarde.motdepasse
# Copie AUSSI ce mot de passe dans ton gestionnaire : sans lui, la sauvegarde est illisible.
sudo bash -c 'set -a; . /etc/nemeton-sauvegarde.env; restic init'
```

Une sauvegarde (à mettre ensuite dans un minuteur quotidien) :

```bash
sudo bash -c 'set -euo pipefail; set -a; . /etc/nemeton-sauvegarde.env
  install -d -m 700 /var/backups/nemeton
  sudo -u postgres pg_dump --format=custom keycloak > /var/backups/nemeton/keycloak.dump
  restic backup $SAUVEGARDE_CHEMINS
  restic forget $SAUVEGARDE_GARDER --prune'
```

**Vérification** (essai de restauration d'un projet dans un dossier témoin)

```bash
sudo bash -c 'set -a; . /etc/nemeton-sauvegarde.env; restic snapshots
  restic restore latest --target /tmp/essai-restauration --include /srv/nemeton/projets'
sudo diff -r /srv/nemeton/projets /tmp/essai-restauration/srv/nemeton/projets && echo identique
sudo rm -rf /tmp/essai-restauration
```

## Mettre à jour (à la main, versions figées)

Une mise à jour par paquet, **dans l'ordre nemeton, nemetonshiny, nemetonmcp** (l'app
dépend du cœur, le connecteur des deux), chacune vérifiée avant la suivante :

1. Dans `/etc/nemetonmcp-versions.env`, changer **une** ligne (`NEMETON_VERSION`, puis
   `NEMETONSHINY_VERSION`, puis `NEMETONMCP_VERSION`) pour une release publiée.
   Pour nemetonmcp, mettre aussi à jour la copie du dépôt :
   `cd ~/nemetonmcp && git fetch --tags && git checkout v<version>`, et comparer
   `deploiement/` avec ce qui est installé (`diff deploiement/nemetonmcp.service
   /etc/systemd/system/nemetonmcp.service`, `diff deploiement/nemetonmcp.env.exemple
   /etc/nemetonmcp.env`).
2. `sudo bash ~/nemetonmcp/deploiement/installer.sh /etc/nemetonmcp-versions.env` : le
   tableau final doit être identique colonne à colonne.
3. `sudo systemctl restart nemetonmcp`.
4. **Vérifier** : `pc$ curl -s https://mcp.<domaine>/sante` rend `{"ok":true}`, puis
   `verifier-projets.R` (étape 7) finit en `statut 0`, ou « liste mes projets » dans
   claude.ai rend le projet.
5. En cas d'échec : remettre l'ancienne version dans le fichier, relancer `installer.sh`
   et redémarrer. C'est le retour arrière.

Le système se met à jour seul pour la sécurité (`unattended-upgrades`). Keycloak se met à
jour à la main : nouvelle archive, lien `/opt/keycloak`, copie de `conf/keycloak.conf`,
droits de `data/` et `lib/quarkus/` (étape 4.2), `kc.sh build`, redémarrage, puis
vérification de l'étape 4.4.
