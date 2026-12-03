# Vigie — direction artistique et design system

Ce document décrit l'interface de Vigie : l'intention, la palette et ses
contrastes, la typographie, les composants, les écrans et l'accessibilité.
Le code correspondant est dans `Sources/DesignSystem/` (app) et
`Widget/WidgetPalette.swift` (widget).

## 1. Intention

Une vigie surveille et prévient. L'app répond d'abord à une question :
« est-ce que tout fonctionne ? », puis aide à comprendre ce qui ne va pas.

- **Calme par défaut.** Fond « ardoise » froid, surfaces cernées d'un filet
  plutôt que d'ombres, aucune décoration. Quand tout va bien, l'écran est
  presque monochrome.
- **La couleur signale l'état.** Vert, rouge, ambre et bleu désignent
  uniquement l'état des sondes (en ligne, en panne, en attente,
  maintenance). Une sonde en panne se voit tout de suite, sans chercher.
- **Les problèmes d'abord.** La liste trie les sondes en panne, puis en
  attente, puis les autres par nom. Le widget suit le même ordre.
- **Natif.** `TabView`, `NavigationStack`, `List`, `Form`, `.searchable`,
  `.refreshable`, actions par balayage, menus contextuels,
  `confirmationDialog` : rien n'imite le web. Sur iOS 26, le bandeau de
  connexion utilise Liquid Glass ; avant, un matériau translucide.
- **Proche d'Uptime Kuma.** La barre de battements reprend celle de
  l'interface web (une case par contrôle, les plus récents à droite), pour
  qu'on s'y retrouve sans apprentissage.

## 2. Palette (`Colors.swift`)

| Jeton | Clair | Sombre | Usage |
| --- | --- | --- | --- |
| `canvas` | `#F3F5F8` | `#0B0E13` | Fond des écrans |
| `surface` | `#FFFFFF` | `#161A21` | Cartes, lignes de liste, widget |
| `sunken` | `#E8EBF0` | `#222833` | Puces, cases vides de la barre de battements |
| `hairline` | `#DDE1E8` | `#2C333F` | Filet des cartes, séparateurs |
| `success` | `#1A7346` | `#4CC38A` | En ligne |
| `danger` | `#C2342D` | `#FF6F66` | En panne, erreurs |
| `warning` | `#95580A` | `#F0A83C` | En attente, disponibilité sous 99 %, certificat proche de l'expiration |
| `info` | `#2E62CF` | `#82A9FF` | Maintenance, informations |
| `muted` | `#5B6676` | `#9AA5B4` | Texte secondaire, sondes en pause ou sans données |
| `onAccent` | `#FFFFFF` | `#0B0E13` | Texte posé sur un aplat de couleur |

Couleurs d'accent (Réglages > Apparence) : indigo par défaut
(`#4A4FD0` / `#A3A6FF`), bleu (`#1F68C9` / `#7FB0FF`), vert (`#1A7346` /
`#55C996`), violet (`#7A45D3` / `#B79BFF`), orange (`#A34C12` /
`#FF9C5A`). Chacune est plus profonde en clair et plus lumineuse en sombre.
L'accent colore les éléments interactifs et le graphique ; jamais un état.

### Contrastes mesurés (WCAG 2.1)

Rapport de contraste de chaque couleur, utilisée comme texte, sur le fond
(`canvas`), les surfaces (`surface`) et les creux (`sunken`), puis du texte
`onAccent` posé sur un aplat de cette couleur. Minimum exigé pour du texte
courant : 4,5:1.

| Couleur | Clair : fond / surface / creux / texte sur aplat | Sombre : fond / surface / creux / texte sur aplat |
| --- | --- | --- |
| success | 5,36 / 5,86 / 4,90 / 5,86 | 8,73 / 7,88 / 6,68 / 8,73 |
| danger | 5,03 / 5,49 / 4,60 / 5,49 | 7,10 / 6,41 / 5,44 / 7,10 |
| warning | 5,23 / 5,71 / 4,78 / 5,71 | 9,55 / 8,62 / 7,31 / 9,55 |
| info | 5,11 / 5,58 / 4,67 / 5,58 | 8,35 / 7,53 / 6,39 / 8,35 |
| muted | 5,33 / 5,82 / 4,87 / 5,82 | 7,75 / 6,99 / 5,93 / 7,75 |
| indigo | 5,79 / 6,32 / 5,29 / 6,32 | 8,70 / 7,85 / 6,66 / 8,70 |
| bleu | 4,95 / 5,41 / 4,53 / 5,41 | 8,80 / 7,94 / 6,73 / 8,80 |
| vert | 5,36 / 5,86 / 4,90 / 5,86 | 9,37 / 8,46 / 7,17 / 9,37 |
| violet | 5,31 / 5,80 / 4,86 / 5,80 | 8,42 / 7,60 / 6,44 / 8,42 |
| orange | 5,34 / 5,83 / 4,88 / 5,83 | 9,35 / 8,44 / 7,15 / 9,35 |

Toutes les paires atteignent 4,5:1. Le minimum est le bleu sur `sunken` en
clair (4,53:1).

**Texte secondaire.** Le gris secondaire d'iOS (`.secondary`) descend vers
3,4:1 sur le fond clair de Vigie. Les textes secondaires utilisent donc
`muted` (au moins 4,87:1). Les en-têtes de section des formulaires gardent le
style du système, qui suit le réglage « Augmenter le contraste ».

## 3. Typographie (`Tokens.swift`)

Tout passe par les styles de texte du système, donc tout suit Dynamic Type.
Les chiffres utilisent la variante arrondie et des chiffres à chasse fixe
(`monospacedDigit`) pour ne pas sauter quand ils changent en direct.

| Jeton | Style | Usage |
| --- | --- | --- |
| `vgDisplay` | Title, Rounded, gras | État d'une sonde, titre de l'écran de connexion |
| `vgMetric` | Title 2, Rounded, gras | Grand chiffre |
| `vgMetricSmall` | Subheadline, Rounded, demi-gras | Temps de réponse, colonnes de chiffres |
| `vgSectionTitle` | Title 3, demi-gras | Titre de section, phrase d'état global |
| `vgCardTitle` | Headline | Titre de carte |
| `vgRowTitle` | Body, medium | Nom d'une sonde |
| `vgLabel` | Subheadline, demi-gras | Puces, libellés d'action |
| `vgSupporting` | Subheadline | Texte d'accompagnement |
| `vgCaption` | Caption | Cible d'une sonde, détails d'une ligne |
| `vgOverline` | Footnote, demi-gras | Surtitres |
| `vgFootnote` | Caption 2 | Repères sous la barre de battements |

## 4. Espacements, rayons, mouvement (`Tokens.swift`)

- Espacements : 4, 8, 12, 16, 20, 24, 32 points (`Spacing.xxs` à `xxl`).
- Rayons : 6, 10, 14, 22 points ; les cartes utilisent 22, les boutons 14.
- Marges latérales : 16 points ; 24 points entre deux sections.
- Cible tactile minimale : 44 × 44 points.
- Mouvement : `snappy` de 0,22 s (appuis) et 0,32 s (changements d'écran).
  Avec « Réduire les animations », un fondu de 0,15 s les remplace
  (`motion(_:value:)`, `Motion.animate`).
- Retour haptique : succès, avertissement et erreur pour la connexion et la
  pause d'une sonde ; sélection pour les filtres.

## 5. Composants (`Components.swift`)

| Composant | Rôle |
| --- | --- |
| `cardBackground()` | Carte : surface, filet, rayon 22 |
| `floatingSurface()` | Bandeau flottant : Liquid Glass (iOS 26) ou matériau |
| `themedList()`, `themedRow()` | Listes et formulaires natifs aux couleurs de l'app |
| `PrimaryButtonStyle` | Action principale, aplat de l'accent |
| `SecondaryButtonStyle` | Action secondaire, teinte légère |
| `PressableStyle` | Ligne ou carte touchable |
| `SettingsLabelStyle` | Icône dans un carré de couleur, comme Réglages |
| `FilterChip` | Filtre avec compteur (Toutes, Problèmes, En ligne, En pause) |
| `Pill` | Pastille courte : « En pause », étiquette, validité |
| `StatusIcon`, `StatusPill` | État d'une sonde : symbole plein et couleur |
| `HeartbeatBarView` | Derniers contrôles, dessinés avec `Canvas` |
| `InlineMessage` | Message dans le flux : information, avertissement, erreur |
| `MetricColumn`, `MetricDivider` | Bandeaux de chiffres |
| `EmptyStateView` | État vide avec une action |
| `SectionHeader` | Titre de section avec un détail à droite |

Chaque état est donné par une icône **et** une couleur, jamais par la couleur
seule : coche (en ligne), croix (en panne), sablier (en attente), clé
(maintenance), pause, point d'interrogation (sans données).

## 6. Écrans

### Connexion

Un `Form` natif : adresse, identifiant, mot de passe, puis le code à six
chiffres si le compte utilise la double authentification. Sous l'adresse,
Vigie montre l'adresse réellement utilisée (ajout de `https://`, retrait de
`/dashboard`…) et un cadenas ouvert si la connexion n'est pas chiffrée. Les
erreurs du serveur sont traduites en phrases claires (mot de passe incorrect,
code refusé, trop de tentatives, proxy qui bloque les WebSockets…). Le
dernier serveur et le dernier identifiant sont préremplis ; le mot de passe,
jamais.

### Sondes

1. Carte de résumé : phrase d'état (« Tout fonctionne », « 1 sonde en
   panne »), nom du serveur, « En direct » ou l'âge des données, puis quatre
   compteurs.
2. Maintenances en cours.
3. Filtres avec compteurs.
4. Les sondes : état, nom, groupe et cible, temps de réponse, disponibilité
   sur 24 heures (en ambre sous 99 %), message d'erreur s'il y en a un, et
   les 30 derniers contrôles.

Recherche (nom, adresse, étiquette), tirer pour rafraîchir, balayage pour
mettre en pause ou reprendre (avec confirmation pour la pause), appui long
pour ouvrir la sonde dans Uptime Kuma. Sans connexion, les dernières données
restent affichées sous un bandeau « Hors ligne » avec un bouton
« Réessayer ».

### Fiche d'une sonde

État en grand et depuis quand, dernier message d'erreur, 50 derniers
contrôles, temps de réponse (actuel et moyen) et disponibilités (24 heures,
30 jours, 1 an, colorées selon le seuil). Le graphique des temps de réponse
(Swift Charts) propose 1 h, 6 h et 24 h, plus 7 et 30 jours avec Uptime Kuma
2.x ; les pannes y sont surlignées en rouge. Suivent le certificat TLS et
l'expiration du domaine (ambre à 14 jours ou moins), les sondes d'un groupe,
les changements d'état et les informations (type, cible, fréquence,
étiquettes aux couleurs d'Uptime Kuma).

### Événements

Les changements d'état de toutes les sondes, groupés par jour
(« Aujourd'hui », « Hier », « Mardi 1 décembre »), avec un filtre « Problèmes
seulement » et le chargement des pages plus anciennes (Uptime Kuma 2.x).

### Réglages

Serveur (adresse, compte, version d'Uptime Kuma et mise à jour disponible),
état de la connexion, apparence (thème, couleur d'accent), explication du
widget, déconnexion avec confirmation.

### Widget

Petit, moyen et grand sur l'écran d'accueil ; circulaire, rectangulaire et
en ligne sur l'écran verrouillé. Il reprend la phrase d'état, les compteurs
et jusqu'à 8 sondes, les problèmes d'abord. Toucher une sonde ouvre sa fiche.
Au-delà d'une heure sans mise à jour, l'heure est remplacée par « Données
d'il y a … » en ambre.

## 7. Accessibilité

- **Dynamic Type** : styles de texte du système partout ; les chiffres se
  réduisent (`minimumScaleFactor`) plutôt que d'être tronqués. Aperçu dédié
  en taille d'accessibilité 3 (`MonitorsView`).
- **VoiceOver** : chaque ligne de sonde se lit comme une phrase (« NAS, En
  panne, disponibilité sur 24 heures 50 % ») ; la barre de battements se
  résume (« 30 derniers contrôles, 2 en panne, dernier : en ligne ») ; le
  graphique annonce sa période, la moyenne et le maximum ; les boutons
  réduits à une icône ont un libellé.
- **Couleur** : jamais seule (voir les composants) ; contrastes ci-dessus.
- **Mouvement** : « Réduire les animations » respecté.
- **Cibles** : 44 points minimum pour les puces, boutons et menus.

## 8. Limites connues

- Les aperçus SwiftUI (`#Preview`, compilés en Debug seulement) n'ont pas pu
  être affichés : le dépôt a été préparé sous Linux, sans Xcode. Ni les
  tailles d'écran (SE, Pro Max), ni le mode sombre, ni les grandes tailles de
  texte n'ont été vérifiés visuellement.
- Les en-têtes de section des formulaires gardent le gris secondaire du
  système (environ 3,4:1 sur le fond clair, plus avec « Augmenter le
  contraste »).
- Les icônes décoratives (écran de connexion, états vides) ont une taille
  fixe ; elles ne portent aucune information.
