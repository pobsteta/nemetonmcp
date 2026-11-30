# Avertissement de l'ADR 0002 : les textes

L'ADR 0002 de la plateforme (`nemetonplateforme/docs/adr/0002-ia-ouverte-a-tous.md`)
ouvre le pilotage par IA à tous, pour tout client MCP, et accepte que « des données de
projet soient lues par le fournisseur du client IA de l'utilisateur, et c'est dit à
l'utilisateur ». Elle demande, « avant le premier usage, [de] dire que les données du
projet lues par l'IA passent chez le fournisseur de son client IA ».

Pascal a décidé le 2026-11-30 (mission 125, question 8) où le dire : **sur la page de
connexion** et **dans la description du connecteur**. Ce fichier est le texte de
référence. Il est repris, mot pour mot :

- dans `keycloak/realm-nemeton.json` (`displayNameHtml` et `localizationTexts` : `loginTitleHtml`,
  `termsTitle`, `termsText`) ;
- dans `r/R/distant.R` (`.AVERTISSEMENT_CONNECTEUR`), que le test
  `test-distant.R` compare au bloc ci-dessous.

Qui change un texte ici change aussi la copie.

## 1. Page de connexion Keycloak

### Bandeau, au-dessus du formulaire

Visible à chaque connexion. Il passe par la clé `loginTitleHtml` des textes du realm,
traduite (Realm settings, Localization, Realm overrides) ; le `displayNameHtml` du realm
porte la version française, au cas où la clé ne serait pas lue par le thème.

**Français (`fr`)**, aussi `displayNameHtml` :

```html
<strong>Néméton</strong><br><small>Les données de projet lues par l'IA passent chez le fournisseur de votre client IA.</small>
```

**Anglais (`en`)** :

```html
<strong>Néméton</strong><br><small>Project data read by the AI goes to the provider of your AI client.</small>
```

### Conditions, à accepter à la première connexion

Action requise « Terms and Conditions » de Keycloak, activée et mise « par défaut »
(voir `README.md`, étape 4). Le texte remplace celui de Keycloak par les clés `termsTitle`
et `termsText` du realm (Realm settings, Localization, Realm overrides).

**Français (`fr`)**

- `termsTitle` : `Vos données et votre client IA`
- `termsText` :

> Néméton se pilote depuis le client IA de votre choix (Claude, ou tout autre client
> MCP). Pour vous répondre, l'IA lit les données de vos projets : noms, parcelles,
> indicateurs, cartes, plan d'actions. Ces données passent alors chez le fournisseur de
> votre client IA, qui les traite selon ses propres conditions, éventuellement hors
> d'Europe. Néméton ne choisit pas ce fournisseur et ne contrôle pas ce qu'il en fait.
> N'ouvrez pas avec l'IA un projet que vous voulez garder confidentiel. En acceptant,
> vous dites avoir compris ce choix.

**Anglais (`en`)**

- `termsTitle` : `Your data and your AI client`
- `termsText` :

> Néméton is driven from the AI client of your choice (Claude, or any other MCP client).
> To answer you, the AI reads your project data: names, parcels, indicators, maps,
> action plan. This data then goes to the provider of your AI client, which handles it
> under its own terms, possibly outside Europe. Néméton does not choose this provider
> and has no control over what it does with the data. Do not open with the AI a project
> you want to keep confidential. By accepting, you state that you understand this
> choice.

## 2. Description du connecteur

Le connecteur la donne lui-même : elle accompagne sa réponse `initialize` (champ
`instructions` du protocole MCP), que le client IA transmet à son modèle. Le modèle est
prié de la redire à l'utilisateur.

<!-- debut-avertissement-connecteur -->
Néméton : projets forestiers, indicateurs et vues cartographiques.
Avertissement : les données de projet que ce connecteur rend à l'IA
passent chez le fournisseur du client IA de l'utilisateur (Anthropic pour Claude),
selon les conditions de ce fournisseur. Néméton ne choisit pas ce fournisseur.
Le dire à l'utilisateur avant de lire ses données pour la première fois
dans une conversation.
<!-- fin-avertissement-connecteur -->

Quand Pascal ajoute le connecteur dans claude.ai, et partout où un champ « description »
est offert (annuaire de connecteurs d'une organisation, documentation d'accueil), on
reprend la phrase d'avertissement ci-dessus.
