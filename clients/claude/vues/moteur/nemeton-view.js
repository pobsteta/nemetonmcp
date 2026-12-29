/*
 * nemeton-view.js — moteur commun des vues nemeton publiées dans Claude.
 *
 * Publié une fois dans un artéfact modèle, puis recopié dans chaque vue de
 * projet (`files: {"nemeton-view.js": {artifact: <modèle>, path: ...}}`).
 * Chaque vue n'apporte que sa page et ses données GeoJSON.
 *
 * Dépend de Leaflet 1.9.4 (global `L`, chargé depuis cdnjs avant ce fichier).
 * Fond vectoriel (commune, sections, contexte) par défaut. Des fonds en tuiles
 * sont proposés seulement si la page porte le signal de victor (PC) :
 * <meta name="nemeton-fonds-externes" content="oui">. Sur claude.ai, aucune
 * tuile n'est demandée.
 */
(function (global) {
  "use strict";

  var NV = {};

  /* ------------------------------------------------------------ langue */

  NV.lang = (function () {
    try {
      var l = (document.documentElement.lang || navigator.language || "fr").slice(0, 2);
      return l === "en" ? "en" : "fr";
    } catch (e) { return "fr"; }
  })();

  var dictionnaires = { fr: {}, en: {} };

  /** Ajoute des traductions : NV.textes({fr: {...}, en: {...}}). */
  NV.textes = function (d) {
    ["fr", "en"].forEach(function (l) {
      Object.keys(d[l] || {}).forEach(function (k) { dictionnaires[l][k] = d[l][k]; });
    });
  };

  /** Traduit une clé ; `{x}` est remplacé par vars.x. */
  NV.t = function (cle, vars) {
    var s = dictionnaires[NV.lang][cle];
    if (s == null) s = dictionnaires.fr[cle];
    if (s == null) s = cle;
    return String(s).replace(/\{(\w+)\}/g, function (_, k) {
      return vars && vars[k] != null ? vars[k] : "";
    });
  };

  /** Applique les traductions aux éléments [data-t] (texte) et [data-t-attr]. */
  NV.traduire = function (racine) {
    (racine || document).querySelectorAll("[data-t]").forEach(function (el) {
      el.textContent = NV.t(el.getAttribute("data-t"));
    });
    (racine || document).querySelectorAll("[data-t-placeholder]").forEach(function (el) {
      el.setAttribute("placeholder", NV.t(el.getAttribute("data-t-placeholder")));
    });
    (racine || document).querySelectorAll("[data-t-title]").forEach(function (el) {
      el.setAttribute("title", NV.t(el.getAttribute("data-t-title")));
      el.setAttribute("aria-label", NV.t(el.getAttribute("data-t-title")));
    });
    document.documentElement.lang = NV.lang;
  };

  NV.changerLangue = function (l) {
    NV.lang = l === "en" ? "en" : "fr";
    NV.stockage.ecrire("nemeton-langue", NV.lang);
    NV.traduire();
  };

  /* ------------------------------------------------------------ formats */

  var formats = {};
  function fmt(dec) {
    var cle = NV.lang + dec;
    if (!formats[cle]) {
      formats[cle] = new Intl.NumberFormat(NV.lang === "en" ? "en-GB" : "fr-FR",
        { minimumFractionDigits: dec, maximumFractionDigits: dec });
    }
    return formats[cle];
  }

  NV.nombre = function (x, dec) {
    if (x == null || x === "" || !isFinite(x)) return "—";
    return fmt(dec == null ? 0 : dec).format(Number(x));
  };

  /** Surface en hectares depuis des m² (contenance cadastrale). */
  NV.hectares = function (m2, dec) {
    return NV.nombre(m2 == null ? null : m2 / 1e4, dec == null ? 2 : dec) + " ha";
  };

  NV.date = function (iso) {
    if (!iso) return "—";
    var d = new Date(String(iso).replace(" ", "T"));
    if (isNaN(d)) return String(iso);
    return d.toLocaleDateString(NV.lang === "en" ? "en-GB" : "fr-FR",
      { day: "numeric", month: "long", year: "numeric" });
  };

  /**
   * Parcelles cadastrales d'une unité de gestion, en clair (« parcelle A 36 »,
   * « parcelles A 15, A 16 »), d'après la propriété `parcelles` écrite par le
   * connecteur. Chaîne vide si elle manque.
   */
  NV.parcellesUG = function (p) {
    var refs = p && p.parcelles ? String(p.parcelles).split(",").map(function (x) { return x.trim(); }).filter(Boolean) : [];
    if (!refs.length) return "";
    var liste = refs.length > 4 ? refs.slice(0, 4).join(", ") + " +" + (refs.length - 4) : refs.join(", ");
    return NV.t(refs.length > 1 ? "nv_parcelles" : "nv_parcelle", { liste: liste });
  };

  NV.echapper = function (s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  };

  /* ------------------------------------------------------------ stockage */

  /* Commodité par lecteur uniquement : peut être vide ou refusé. */
  NV.stockage = {
    lire: function (cle, defaut) {
      try {
        var v = global.localStorage.getItem(cle);
        return v == null ? defaut : JSON.parse(v);
      } catch (e) { return defaut; }
    },
    ecrire: function (cle, valeur) {
      try { global.localStorage.setItem(cle, JSON.stringify(valeur)); } catch (e) { /* sans stockage */ }
    },
    effacer: function (cle) {
      try { global.localStorage.removeItem(cle); } catch (e) { /* sans stockage */ }
    }
  };

  /* ------------------------------------------------------------ données */

  /**
   * Charge un fichier publié à côté de la page (fetch relatif), ou, à défaut,
   * un bloc <script type="application/json" data-fichier="nom"> embarqué.
   * Rend null si le fichier est absent.
   */
  NV.charger = function (nom) {
    var bloc = document.querySelector('script[type="application/json"][data-fichier="' + nom + '"]');
    if (bloc) {
      try { return Promise.resolve(JSON.parse(bloc.textContent)); } catch (e) { return Promise.reject(e); }
    }
    return fetch(nom, { cache: "no-cache" }).then(function (r) {
      // Le service d'artéfacts ne sert pas l'extension .geojson : un GeoJSON
      // y est publié en .geo.json (sans collision avec plan.json, par
      // exemple). On essaie ce nom-là à défaut.
      if (r.status === 404 && /\.geojson$/.test(nom)) return NV.charger(nom.replace(/\.geojson$/, ".geo.json"));
      if (r.status === 404) return null;
      if (!r.ok) throw new Error(nom + " : HTTP " + r.status);
      return r.json();
    });
  };

  /* ------------------------------------------------------------ couleurs */

  NV.css = function (nom) {
    return getComputedStyle(document.documentElement).getPropertyValue(nom).trim();
  };

  function hexRgb(h) {
    h = h.replace("#", "");
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
  }
  function rgbHex(c) {
    return "#" + c.map(function (v) {
      var s = Math.round(Math.max(0, Math.min(255, v))).toString(16);
      return s.length === 1 ? "0" + s : s;
    }).join("");
  }
  function interpoler(stops, t) {
    t = Math.max(0, Math.min(1, t));
    var n = stops.length - 1, i = Math.min(n - 1, Math.floor(t * n)), f = t * n - i;
    var a = hexRgb(stops[i]), b = hexRgb(stops[i + 1]);
    return rgbHex([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f]);
  }

  /* Palettes perceptuelles : viridis (scores 0–100), divergente (écarts). */
  NV.palettes = {
    viridis: ["#440154", "#482878", "#3e4989", "#31688e", "#26828e",
              "#1f9e89", "#35b779", "#6ece58", "#b5de2b", "#fde725"],
    divergente: ["#b2182b", "#d6604d", "#f4a582", "#fddbc7", "#f7f7f7",
                 "#d1e5f0", "#92c5de", "#4393c3", "#2166ac"]
  };

  /** Couleur d'un score 0–100 ; null si la valeur manque. */
  NV.couleurScore = function (v, palette) {
    if (v == null || v === "" || !isFinite(v)) return null;
    return interpoler(NV.palettes[palette || "viridis"], Number(v) / 100);
  };

  /*
   * Carte bivariée 5 × 5 : classe de A en abscisse, de B en ordonnée,
   * couleur interpolée entre les quatre coins (bas-bas, A haut, B haut,
   * tous deux hauts). Même lecture que la légende 5 × 5 de nemeton.
   */
  NV.bivarie = {
    coins: { bb: "#e8e8e8", ah: "#5ac8c8", bh: "#be64ac", hh: "#3b4994" },
    classe: function (v) {
      if (v == null || !isFinite(v)) return null;
      return Math.min(4, Math.floor(Number(v) / 20));
    },
    couleur: function (ca, cb) {
      if (ca == null || cb == null) return null;
      var c = NV.bivarie.coins;
      var bas = hexRgb(interpoler([c.bb, c.ah], ca / 4)), haut = hexRgb(interpoler([c.bh, c.hh], ca / 4));
      return interpoler([rgbHex(bas), rgbHex(haut)], cb / 4);
    }
  };

  /** Texte lisible (clair ou sombre) sur un fond donné. */
  NV.contraste = function (fond) {
    var c = hexRgb(fond);
    var l = (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]) / 255;
    return l > 0.55 ? "#14201a" : "#ffffff";
  };

  /* ------------------------------------------------------------ carte */

  /**
   * Carte Leaflet sans fond tuilé. Les couches vectorielles passent par le
   * rendu SVG pour pouvoir utiliser le motif de hachures des valeurs
   * manquantes (fillColor: "url(#nv-hachures)").
   */
  NV.carte = function (el, options) {
    var rendu = L.svg();
    var carte = L.map(el, Object.assign({
      zoomSnap: 0.25,
      zoomDelta: 0.5,
      preferCanvas: false,
      attributionControl: true,
      boxZoom: false,
      // Un seul rendu pour les parcelles, qui sait atténuer leur remplissage.
      renderer: rendu
    }, options || {}));
    carte.attributionControl.setPrefix(false);
    carte.createPane("reperes").style.zIndex = 350;
    carte.createPane("contexte").style.zIndex = 360;
    carte.createPane("surlignage").style.zIndex = 450;
    if (NV.fondsPermis()) NV.selecteurFond(carte, rendu);
    return carte;
  };

  /* ------------------------------------------------------------ fonds */

  function ign(couche, format) {
    return "https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=" + couche +
      "&STYLE=normal&FORMAT=" + format + "&TILEMATRIXSET=PM&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}";
  }
  function lien(url, texte) {
    return '<a href="' + url + '" target="_blank" rel="noopener noreferrer">' + texte + "</a>";
  }
  var OSM_DROITS = lien("https://www.openstreetmap.org/copyright", "© OpenStreetMap contributors");

  /* OSM et OpenTopoMap : serveurs non prévus pour une application diffusée à
   * grande échelle ; à remplacer par le Plan IGN à la vente. */
  NV.FONDS = [
    { id: "simple" },
    { id: "osm", famille: "OpenStreetMap", zoomMax: 19,
      url: "https://tile.openstreetmap.org/{z}/{x}/{y}.png" },
    { id: "topo", famille: "OpenStreetMap", zoomMax: 17, sousDomaines: "abc",
      url: "https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png" },
    { id: "photo", famille: "IGN", zoomMax: 19, url: ign("ORTHOIMAGERY.ORTHOPHOTOS", "image/jpeg") },
    { id: "plan", famille: "IGN", zoomMax: 19, url: ign("GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2", "image/png") }
  ];

  NV.attributionFond = function (f) {
    if (f.id === "osm") return OSM_DROITS;
    if (f.id === "topo") {
      return NV.t("fond_donnees") + " " + OSM_DROITS + ", SRTM | " + NV.t("fond_style") + " © " +
        lien("https://opentopomap.org", "OpenTopoMap") + " (" +
        lien("https://creativecommons.org/licenses/by-sa/3.0/", "CC-BY-SA") + ")";
    }
    return f.famille === "IGN" ? "© " + lien("https://geoservices.ign.fr", "IGN") + ", " +
      lien("https://www.etalab.gouv.fr/licence-ouverte-open-licence", "Licence Ouverte 2.0") : "";
  };

  /** Vrai seulement si le serveur de la page le dit (victor, sur le PC). */
  NV.fondsPermis = function () {
    var m = document.querySelector('meta[name="nemeton-fonds-externes"]');
    return !!m && m.getAttribute("content") === "oui";
  };

  NV.fondChoisi = function () {
    var id = NV.stockage.lire("nemeton-fond", "simple");
    return NV.FONDS.filter(function (f) { return f.id === id; })[0] || NV.FONDS[0];
  };

  /** Compte les images en échec de suite ; au troisième, appelle repli (une fois). */
  NV.suiviTuiles = function (repli) {
    var echecs = 0, fini = false;
    return {
      recue: function () { echecs = 0; },
      echec: function () { if (!fini && ++echecs >= 3) { fini = true; repli(); } }
    };
  };

  /** Opacité d'un remplissage ; les hachures « manquant » restent lisibles. */
  NV.remplissage = function (opacite, couleur, facteur) {
    if (String(couleur).indexOf("nv-hachures") >= 0) facteur = Math.max(facteur, 0.7);
    return Math.round(opacite * facteur * 1000) / 1000;
  };

  /** Liste des fonds et curseur de remplissage, en haut à droite de la carte. */
  NV.selecteurFond = function (carte, rendu) {
    var tuiles = null, facteur = 1;
    var dessiner = rendu._updateStyle;
    rendu._updateStyle = function (couche) {
      dessiner.call(this, couche);
      var o = couche.options;
      if (facteur !== 1 && o.fill && couche._path) {
        couche._path.setAttribute("fill-opacity", NV.remplissage(o.fillOpacity, o.fillColor || o.color, facteur));
      }
    };

    var boite, liste, curseur, message;
    function reglage() {
      var v = Number(NV.stockage.lire("nemeton-remplissage", 0.6));
      return v >= 0 && v <= 1 ? v : 0.6;
    }
    function redessiner() {
      carte.eachLayer(function (c) { if (c._path && c._renderer === rendu) rendu._updateStyle(c); });
    }
    function poser(f) {
      if (tuiles) { tuiles.remove(); tuiles = null; }
      var externe = !!f.url;
      facteur = externe ? reglage() : 1;
      carte.getContainer().classList.toggle("nv-fond-externe", externe);
      boite.querySelector(".nv-fond__remplissage").hidden = !externe;
      liste.value = f.id;
      redessiner();
      if (!externe) return;
      var suivi = NV.suiviTuiles(replier);
      tuiles = L.tileLayer(f.url, {
        subdomains: f.sousDomaines || "abc", maxNativeZoom: f.zoomMax, maxZoom: 22,
        keepBuffer: 0, updateWhenIdle: true, attribution: NV.attributionFond(f),
        // L'origine seule : OSM l'exige, et aucun identifiant de projet ne part.
        referrerPolicy: "strict-origin-when-cross-origin"
      });
      tuiles.on("tileload", suivi.recue).on("tileerror", suivi.echec).addTo(carte);
    }
    /* Repli sans toucher au choix gardé : il sera réessayé à la prochaine vue. */
    function replier() {
      poser(NV.FONDS[0]);
      message.textContent = NV.t("fond_repli");
    }

    var controle = L.control({ position: "topright" });
    controle.onAdd = function () {
      boite = L.DomUtil.create("div", "nv-fond");
      var familles = {}, options = "";
      NV.FONDS.forEach(function (f) {
        var o = '<option value="' + f.id + '">' + NV.echapper(NV.t("fond_" + f.id)) + "</option>";
        if (f.famille) familles[f.famille] = (familles[f.famille] || "") + o; else options += o;
      });
      Object.keys(familles).forEach(function (k) {
        options += '<optgroup label="' + k + '">' + familles[k] + "</optgroup>";
      });
      boite.innerHTML = "<label>" + NV.echapper(NV.t("fond_titre")) +
        ' <select class="nv-fond__liste">' + options + "</select></label>" +
        '<label class="nv-fond__remplissage">' + NV.echapper(NV.t("fond_remplissage")) +
        ' <input type="range" min="0" max="1" step="0.05"></label>' +
        '<p class="nv-fond__message" role="status"></p>';
      liste = boite.querySelector("select");
      curseur = boite.querySelector("input");
      message = boite.querySelector("p");
      curseur.value = reglage();
      liste.addEventListener("change", function () {
        var f = NV.FONDS.filter(function (x) { return x.id === liste.value; })[0];
        NV.stockage.ecrire("nemeton-fond", f.id);
        message.textContent = "";
        if (f.url && global.navigator.onLine === false) replier(); else poser(f);
      });
      curseur.addEventListener("input", function () {
        NV.stockage.ecrire("nemeton-remplissage", Number(curseur.value));
        facteur = Number(curseur.value);
        redessiner();
      });
      L.DomEvent.disableClickPropagation(boite);
      L.DomEvent.disableScrollPropagation(boite);
      return boite;
    };
    controle.addTo(carte);
    var choix = NV.fondChoisi();
    if (choix.url && global.navigator.onLine === false) replier(); else poser(choix);
  };

  /** Ajoute (une fois) le motif de hachures dans le SVG du rendu Leaflet. */
  NV.motifHachures = function (carte) {
    var svg = carte.getPanes().overlayPane.querySelector("svg");
    if (!svg || svg.querySelector("#nv-hachures")) return;
    var ns = "http://www.w3.org/2000/svg";
    var defs = document.createElementNS(ns, "defs");
    var p = document.createElementNS(ns, "pattern");
    p.setAttribute("id", "nv-hachures");
    p.setAttribute("patternUnits", "userSpaceOnUse");
    p.setAttribute("width", "7");
    p.setAttribute("height", "7");
    p.setAttribute("patternTransform", "rotate(45)");
    var fond = document.createElementNS(ns, "rect");
    fond.setAttribute("width", "7"); fond.setAttribute("height", "7");
    fond.setAttribute("fill", NV.css("--nv-manquant-fond") || "#d9dcd6");
    var l = document.createElementNS(ns, "line");
    l.setAttribute("x1", "0"); l.setAttribute("y1", "0");
    l.setAttribute("x2", "0"); l.setAttribute("y2", "7");
    l.setAttribute("stroke", NV.css("--nv-manquant-trait") || "#8a9088");
    l.setAttribute("stroke-width", "2");
    p.appendChild(fond); p.appendChild(l); defs.appendChild(p);
    svg.insertBefore(defs, svg.firstChild);
  };

  /** Couche de repère (contour communal, sections, contexte) non interactive. */
  NV.repere = function (carte, geojson, style, pane) {
    if (!geojson) return null;
    return L.geoJSON(geojson, {
      pane: pane || "reperes",
      interactive: false,
      style: function (f) { return typeof style === "function" ? style(f) : style; }
    }).addTo(carte);
  };

  /** Style du fond de contexte BD TOPO selon la propriété `couche`. */
  NV.styleContexte = function (f) {
    var c = f.properties && f.properties.couche;
    if (c === "plan_eau") return { color: NV.css("--nv-eau"), weight: 0.5, fillColor: NV.css("--nv-eau"), fillOpacity: 0.35 };
    if (c === "cours_eau") return { color: NV.css("--nv-eau"), weight: 1.4, opacity: 0.9 };
    var imp = Number(f.properties && f.properties.importance) || 5;
    return { color: NV.css("--nv-route"), weight: imp <= 2 ? 2.2 : imp <= 4 ? 1.3 : 0.7, opacity: 0.8 };
  };

  /* ------------------------------------------------------------ radar */

  /**
   * Radar SVG à n axes. series : [{valeurs: [0–100 | null], classe}].
   * Les valeurs manquantes ne sont pas tracées à zéro : le point est omis et
   * l'axe est marqué « manquant ».
   */
  NV.radar = function (el, axes, series, options) {
    options = options || {};
    var taille = options.taille || 300, cx = taille / 2, cy = taille / 2;
    var r = taille / 2 - (options.marge || 46), n = axes.length;
    var ns = "http://www.w3.org/2000/svg";
    function pt(i, v) {
      var a = -Math.PI / 2 + (2 * Math.PI * i) / n;
      return [cx + Math.cos(a) * r * v / 100, cy + Math.sin(a) * r * v / 100];
    }
    var h = [];
    h.push('<svg xmlns="' + ns + '" viewBox="0 0 ' + taille + " " + taille + '" role="img" class="nv-radar">');
    if (options.titre) h.push("<title>" + NV.echapper(options.titre) + "</title>");
    [20, 40, 60, 80, 100].forEach(function (g) {
      var pts = axes.map(function (_, i) { return pt(i, g).join(","); }).join(" ");
      h.push('<polygon class="nv-radar__grille" points="' + pts + '"/>');
    });
    axes.forEach(function (ax, i) {
      var p = pt(i, 100), q = pt(i, 116);
      var ancre = Math.abs(q[0] - cx) < 4 ? "middle" : q[0] > cx ? "start" : "end";
      var manque = series.length && series.every(function (s) { return s.valeurs[i] == null; });
      h.push('<line class="nv-radar__axe" x1="' + cx + '" y1="' + cy + '" x2="' + p[0] + '" y2="' + p[1] + '"/>');
      h.push('<text class="nv-radar__label' + (manque ? " nv-radar__label--manquant" : "") +
        '" x="' + q[0] + '" y="' + q[1] + '" text-anchor="' + ancre + '" dominant-baseline="middle">' +
        NV.echapper(ax.court || ax.label) + "</text>");
    });
    series.forEach(function (s) {
      var pts = [];
      s.valeurs.forEach(function (v, i) { if (v != null && isFinite(v)) pts.push(pt(i, v)); });
      if (pts.length > 2) {
        h.push('<polygon class="nv-radar__serie ' + (s.classe || "") + '" points="' +
          pts.map(function (p) { return p.join(","); }).join(" ") + '"/>');
      }
      pts.forEach(function (p) {
        h.push('<circle class="nv-radar__point ' + (s.classe || "") + '" cx="' + p[0] + '" cy="' + p[1] + '" r="2.6"/>');
      });
    });
    h.push("</svg>");
    el.innerHTML = h.join("");
  };

  /* ------------------------------------------------------------ capacités */

  /** Résout une capacité d'artéfact, ou null hors de claude.ai. */
  NV.capacite = function (nom) {
    try {
      if (global.claude && typeof global.claude.use === "function") {
        return global.claude.use(nom).catch(function () { return null; });
      }
    } catch (e) { /* hors viewer */ }
    return Promise.resolve(null);
  };

  /*
   * Serveur nemeton appelé par NV.appeler. Une vue déclare dans son manifeste
   * le connecteur claude.ai distant (son nom affiché, lot 2), le serveur local
   * de l'application de bureau (`host:nemeton`, lot 1), ou les deux.
   * NV.connecter retient celui qui répond pour ce lecteur.
   */
  NV.SERVEUR = "host:nemeton";

  /**
   * Choisit le serveur nemeton joignable : un connecteur distant d'abord
   * (il sert tous les lecteurs autorisés d'une vue partagée), sinon le
   * serveur local. Rend son nom, ou null si aucun ne répond ici.
   */
  NV.connecter = function (mcp) {
    if (!mcp || typeof mcp.listTools !== "function") return Promise.resolve(null);
    return mcp.listTools().then(function (r) {
      var servis = ((r && r.servers) || []).filter(function (s) {
        return s && s.server && s.tools && s.tools.length && s.kind !== "artifact";
      }).map(function (s) { return s.server; });
      var choix = servis.filter(function (n) { return n.indexOf("host:") !== 0; })[0] || servis[0] || null;
      if (choix) NV.SERVEUR = choix;
      return choix;
    }, function () { return null; });
  };

  /** Capacité mcp reliée à un serveur nemeton, ou null. */
  NV.capaciteNemeton = function () {
    return NV.capacite("mcp").then(function (m) {
      return NV.connecter(m).then(function (s) { return s ? m : null; });
    });
  };

  var messagesMcp = {
    server_not_connected: "mcp_non_connecte",
    needs_reauth: "mcp_reauth",
    not_in_manifest: "mcp_refuse",
    not_granted: "mcp_refuse",
    blocked_by_policy: "mcp_politique",
    approval_required: "mcp_politique",
    cancelled: "mcp_annule",
    server_unavailable: "mcp_indisponible",
    selection_required: "mcp_non_connecte"
  };

  /** Message lisible pour une erreur de la capacité mcp. */
  NV.messageMcp = function (err) {
    if (err && err.nemeton) return err.message;
    var code = err && err.code;
    if (code === "tool_error") return NV.t("mcp_erreur_outil", { message: err.message || "" });
    if ((code === "server_not_connected" || code === "selection_required") && NV.SERVEUR.indexOf("host:") !== 0) {
      return NV.t("mcp_non_connecte_distant", { serveur: NV.SERVEUR });
    }
    return NV.t(messagesMcp[code] || "mcp_erreur", { code: code || "?" });
  };

  /**
   * Appelle un outil du connecteur nemeton. Rend le JSON de l'outil quand
   * `ok` est vrai ; rejette avec {nemeton: true, classe, message, candidats}
   * quand l'outil répond `ok: false`, ou avec l'erreur de la capacité.
   */
  NV.appeler = function (mcp, outil, entree, options) {
    return mcp.callTool(NV.SERVEUR, outil, entree, options).then(function (res) {
      var p = res && res.payload;
      if (typeof p === "string") { try { p = JSON.parse(p); } catch (e) { /* texte brut */ } }
      if (p && p.ok === false) throw NV.erreurNemeton(p);
      return p;
    }, function (err) {
      // Les erreurs du connecteur sortent en isError : la capacité mcp rejette
      // (tool_error) ; le JSON de l'erreur est relu dans le rejet.
      var p = NV.lireErreurOutil(err);
      throw p ? NV.erreurNemeton(p) : err;
    });
  };

  /** Erreur JS d'une réponse `{ok: false, code, classe, erreur, action, ...}`. */
  NV.erreurNemeton = function (p) {
    var err = new Error(p.erreur || p.code || "erreur");
    err.nemeton = true;
    ["classe", "code", "action", "candidats", "jeton", "apercu", "projet", "projet_nom", "expire_a"]
      .forEach(function (k) { if (p[k] != null) err[k] = p[k]; });
    return err;
  };

  /** JSON `{ok: false, ...}` porté par un rejet tool_error, ou null. */
  NV.lireErreurOutil = function (err) {
    if (!err) return null;
    var sources = [err.payload, err.result && err.result.payload, err.text, err.message, err.detail];
    for (var i = 0; i < sources.length; i++) {
      var s = sources[i];
      if (s && typeof s === "object" && s.ok === false) return s;
      if (typeof s !== "string") continue;
      var debut = s.indexOf("{"), fin = s.lastIndexOf("}");
      if (debut < 0 || fin <= debut) continue;
      try {
        var p = JSON.parse(s.slice(debut, fin + 1));
        if (p && p.ok === false) return p;
      } catch (e) { /* pas du JSON */ }
    }
    return null;
  };

  /**
   * Écriture dans un projet existant (plan d'actions) : le connecteur demande
   * une confirmation (erreur confirmation_requise portant un jeton) avant
   * d'écrire. Dans une vue, la personne a déjà validé son geste (bouton
   * Enregistrer, Valider…) : l'appel est refait avec le jeton.
   */
  NV.ecrire = function (mcp, outil, entree, options) {
    return NV.appeler(mcp, outil, entree, options).catch(function (e) {
      if (!e || e.code !== "confirmation_requise" || !e.jeton) throw e;
      return NV.appeler(mcp, outil, Object.assign({}, entree, { jeton: e.jeton }), options);
    });
  };

  /** Copie dans le presse-papiers, avec repli sur la sélection du texte. */
  NV.copier = function (texte, zone) {
    try {
      return navigator.clipboard.writeText(texte).then(function () { return true; }, function () {
        if (zone) { zone.focus(); zone.select(); }
        return false;
      });
    } catch (e) {
      if (zone) { zone.focus(); zone.select(); }
      return Promise.resolve(false);
    }
  };

  /** Petit message temporaire dans un élément [role=status]. */
  NV.annoncer = function (el, texte, duree) {
    if (!el) return;
    el.textContent = texte;
    clearTimeout(el._nvMinuteur);
    if (duree !== 0) el._nvMinuteur = setTimeout(function () { el.textContent = ""; }, duree || 4000);
  };

  NV.mouvementReduit = function () {
    try { return global.matchMedia("(prefers-reduced-motion: reduce)").matches; } catch (e) { return false; }
  };

  NV.textes({
    fr: {
      fond_titre: "Fond", fond_simple: "Simple", fond_osm: "Standard", fond_topo: "OpenTopoMap",
      fond_photo: "Photo aérienne", fond_plan: "Plan IGN", fond_remplissage: "Remplissage",
      fond_donnees: "Données :", fond_style: "style :",
      fond_repli: "Les images du fond ne viennent pas : retour au fond simple.",
      mcp_non_connecte: "Le connecteur nemeton ne répond pas ici : ouvrez cette vue dans l'application Claude de bureau où le serveur nemeton est installé.",
      mcp_non_connecte_distant: "Ajoutez le connecteur « {serveur} » dans Réglages → Connecteurs de claude.ai, puis rouvrez cette vue.",
      mcp_reauth: "Reconnectez le connecteur nemeton dans Réglages → Connecteurs.",
      mcp_refuse: "L'accès au connecteur nemeton n'est pas autorisé pour cette vue. Vous pouvez l'activer dans le menu Autorisations de l'artéfact.",
      mcp_politique: "La politique de votre organisation bloque cet outil nemeton.",
      mcp_annule: "Appel annulé.",
      mcp_indisponible: "Le serveur nemeton ne répond pas pour le moment. Réessayez dans un instant.",
      mcp_erreur_outil: "nemeton a refusé l'opération : {message}",
      mcp_erreur: "Appel au connecteur nemeton en échec ({code}).",
      nv_parcelle: "parcelle {liste}", nv_parcelles: "parcelles {liste}"
    },
    en: {
      fond_titre: "Background", fond_simple: "Simple", fond_osm: "Standard", fond_topo: "OpenTopoMap",
      fond_photo: "Aerial photo", fond_plan: "IGN map", fond_remplissage: "Fill",
      fond_donnees: "Map data:", fond_style: "map style:",
      fond_repli: "The background images do not come through: back to the simple background.",
      mcp_non_connecte: "The nemeton connector does not answer here: open this view in the Claude desktop app where the nemeton server is installed.",
      mcp_non_connecte_distant: "Add the “{serveur}” connector in claude.ai Settings → Connectors, then reopen this view.",
      mcp_reauth: "Reconnect the nemeton connector in Settings → Connectors.",
      mcp_refuse: "Access to the nemeton connector is not allowed for this view. You can turn it on in the artifact's Permissions menu.",
      mcp_politique: "Your organization's policy blocks this nemeton tool.",
      mcp_annule: "Call cancelled.",
      mcp_indisponible: "The nemeton server is not answering right now. Try again in a moment.",
      mcp_erreur_outil: "nemeton refused the operation: {message}",
      mcp_erreur: "Call to the nemeton connector failed ({code}).",
      nv_parcelle: "parcel {liste}", nv_parcelles: "parcels {liste}"
    }
  });

  var langueMemorisee = NV.stockage.lire("nemeton-langue", null);
  if (langueMemorisee === "fr" || langueMemorisee === "en") NV.lang = langueMemorisee;

  global.NV = NV;
})(window);
