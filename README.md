# Vigie

Application iPhone native pour suivre son serveur
[Uptime Kuma](https://github.com/louislam/uptime-kuma) : l'état des sondes en
direct, les temps de réponse, les pannes et les certificats, depuis le
téléphone. Elle se connecte au serveur comme son interface web, avec le même
identifiant et le même mot de passe. L'interface est en français.

- Identifiant de bundle : `fr.arthurp.vigie` (widget : `fr.arthurp.vigie.widget`)
- Cible : iPhone, iOS 17.0 ou ultérieur, portrait
- Langage : Swift 6, concurrence stricte
- Interface : SwiftUI, Swift Charts, SF Symbols
- Réseau : Socket.IO v4 sur WebSocket (`URLSessionWebSocketTask`), écrit pour
  l'app, sans bibliothèque
- Stockage : trousseau d'iOS (jeton de session), `UserDefaults`, App Group
  pour le widget
- Widget : WidgetKit, écran d'accueil et écran verrouillé
- Arrière-plan : `BackgroundTasks` (rafraîchissement du widget)
- Génération du projet : XcodeGen
- Intégration continue : Codemagic (IPA pour SideStore)
- Dépendances externes : aucune

> **État de validation (3 décembre 2026).** Le cœur (protocole, modèles,
> session, formats) est testé sous Linux avec Swift 6.4 : 147 tests, 0 échec.
> La connexion et la session sont testées contre de vrais serveurs Uptime
> Kuma lancés dans Docker : 16 tests, 0 échec, sur **2.5.13** et sur
> **1.23.17**. Le build Codemagic n° 1 est vert : 144 tests du cœur sur macOS
> (les 3 autres ne concernent que Linux), 7 tests iOS sur simulateur,
> compilation Release sans avertissement, IPA SideStore avec le groupe d'apps
> du widget. L'app n'a pas encore été essayée sur un iPhone. Voir « Limites
> connues ».

## Sommaire

- [Fonctionnalités](#fonctionnalités)
- [Compatibilité avec Uptime Kuma](#compatibilité-avec-uptime-kuma)
- [Données et confidentialité](#données-et-confidentialité)
- [Structure du projet](#structure-du-projet)
- [Fonctionnement](#fonctionnement)
- [Prérequis](#prérequis)
- [Générer et lancer le projet sur macOS](#générer-et-lancer-le-projet-sur-macos)
- [Tests](#tests)
- [Compilation Codemagic et installation avec SideStore](#compilation-codemagic-et-installation-avec-sidestore)
- [Dépannage](#dépannage)
- [Limites connues](#limites-connues)
- [Publication sur GitHub](#publication-sur-github)

## Fonctionnalités

### Connexion

- Adresse du serveur telle qu'on la tape dans le navigateur :
  `kuma.exemple.fr`, `https://kuma.exemple.fr/dashboard`,
  `192.168.1.10:3001`… Vigie ajoute `https://` (ou `http://` pour une
  adresse locale) et retire le chemin des pages web.
- Identifiant et mot de passe, puis code à six chiffres si le compte utilise
  la double authentification.
- Serveurs dont l'authentification est désactivée : laisser les champs vides.
- Erreurs expliquées : mot de passe incorrect, code refusé, trop de
  tentatives, serveur injoignable, certificat refusé, proxy qui bloque les
  WebSockets, adresse qui n'est pas un Uptime Kuma.
- La session reste ouverte : seul le jeton de session est gardé, dans le
  trousseau. Si le serveur le refuse (mot de passe changé), Vigie revient à
  l'écran de connexion avec un message.

### Sondes

- Résumé : « Tout fonctionne », « 1 sonde en panne »… et les compteurs (en
  ligne, en panne, en attente, en pause).
- Maintenances en cours.
- Filtres : toutes, problèmes, en ligne, en pause ; recherche par nom,
  adresse ou étiquette.
- Pour chaque sonde : état, groupe et cible, temps de réponse, disponibilité
  sur 24 heures, dernier message d'erreur et les 30 derniers contrôles.
- Les problèmes d'abord, puis par nom.
- Données en direct tant que l'app est ouverte ; tirer pour rafraîchir.
- Pause et reprise d'une sonde (balayage ou menu), avec confirmation.
- Ouverture d'une sonde dans l'interface web d'Uptime Kuma.

### Fiche d'une sonde

- État et depuis quand, dernier message d'erreur.
- Les 50 derniers contrôles.
- Temps de réponse actuel et moyen sur 24 heures ; disponibilité sur
  24 heures, 30 jours et 1 an.
- Graphique des temps de réponse sur 1 h, 6 h, 24 h, 7 jours et 30 jours,
  pannes surlignées.
- Certificat TLS et expiration du nom de domaine.
- Sondes d'un groupe.
- Changements d'état (pannes, retours en ligne), avec les plus anciens à la
  demande.
- Type, cible, fréquence des contrôles, description et étiquettes.

### Événements

Tous les changements d'état, jour par jour, avec un filtre « Problèmes
seulement ». Toucher un événement ouvre la fiche de la sonde.

### Réglages

Serveur, compte, version d'Uptime Kuma (et mise à jour disponible), état de
la connexion, thème (système, clair, sombre), couleur d'accent, explication
du widget, déconnexion.

### Widget

- Écran d'accueil : petit (état global), moyen (état et 4 sondes), grand
  (compteurs et 8 sondes).
- Écran verrouillé : circulaire, rectangulaire et en ligne.
- Toucher le widget ouvre Vigie ; toucher une sonde ouvre sa fiche.
- Le widget ne se connecte jamais au serveur : il affiche ce que l'app a
  écrit pour lui. Il se met à jour quand l'app est ouverte, et en
  arrière-plan quand iOS le permet (en général toutes les 15 à 30 minutes ou
  plus). Au-delà d'une heure, il signale des données anciennes.

### Ce que Vigie ne fait pas

- **Pas de notifications.** Pour être alerté d'une panne, gardez les
  notifications d'Uptime Kuma (ntfy, Pushover, Telegram, e-mail…) : elles
  partent du serveur, même téléphone éteint.
- Pas de création, modification ou suppression de sondes, de pages de statut,
  de maintenances ni de réglages de notifications : l'interface web reste
  l'outil d'administration.
- Un seul serveur à la fois.

## Compatibilité avec Uptime Kuma

| Version | État | Différences |
| --- | --- | --- |
| 2.x | Testée (2.5.13) | Toutes les fonctionnalités |
| 1.23 | Testée (1.23.17) | Graphique limité à 1 h, 6 h et 24 h ; changements d'état : ceux reçus à la connexion, sans chargement des plus anciens |
| 2.0 bêta | Non testée | Même protocole que la 2.x a priori |
| 3.0 (bêta) | Non prise en charge | Sa procédure de connexion change ; Vigie l'explique au lieu d'attendre |

Conditions côté serveur :

- **WebSocket.** Derrière un proxy (Nginx, Caddy, Traefik, Cloudflare
  Tunnel…), les WebSockets doivent passer, comme pour l'interface web.
- **Certificat.** En HTTPS, le certificat doit être reconnu par iOS (Let's
  Encrypt convient). Les certificats auto-signés ne sont pas acceptés ; sur un
  réseau local ou un VPN, utilisez `http://`.
- **Pas de portail d'authentification** devant Uptime Kuma (Cloudflare
  Access, Authelia, authentification basique du proxy…) : Vigie ne sait
  pas le franchir.

## Données et confidentialité

Vigie ne parle qu'à votre serveur. Aucune statistique d'usage, aucun service
tiers.

| Donnée | Où | Commentaire |
| --- | --- | --- |
| Adresse du serveur, identifiant | `UserDefaults` de l'app | Pour préremplir la connexion |
| Jeton de session | Trousseau d'iOS | `AfterFirstUnlockThisDeviceOnly` : jamais sauvegardé ni transféré, lisible en arrière-plan après le premier déverrouillage |
| Mot de passe, code 2FA | Nulle part | Envoyés une fois au serveur, puis oubliés |
| Instantané du widget | App Group `group.fr.arthurp.vigie` | Nom du serveur, compteurs, et pour 8 sondes au plus : nom, état, temps de réponse, disponibilité |
| Thème, accent, filtre | `UserDefaults` de l'app | |

Les réglages d'une sonde envoyés par le serveur peuvent contenir des secrets
(mots de passe d'authentification, en-têtes, chaînes de connexion à une base
de données). Vigie ne les décode pas, ne les garde pas et ne les affiche pas ;
pour une sonde de base de données, la cible n'est pas montrée.

**À savoir sur le jeton.** Un jeton Uptime Kuma n'expire pas : il donne
accès au compte tant que le mot de passe ne change pas. « Se déconnecter »
l'efface de l'iPhone. En cas de perte du téléphone, changez le mot de passe
dans Uptime Kuma : tous les jetons existants sont alors refusés.

## Structure du projet

```text
.
├── Package.swift            Cœur testable sous Linux (SwiftPM)
├── project.yml              Projet Xcode (XcodeGen)
├── codemagic.yaml           Build iOS non signé et IPA SideStore
├── Config/                  Info.plist et entitlements de l'app et du widget
├── Shared/                  Constantes et stockage partagés app ↔ widget
├── Sources/
│   ├── App/                 Point d'entrée, objets de l'app, navigation
│   ├── Domain/              Pur : Socket.IO, modèles Uptime Kuma, état du
│   │                        tableau de bord, formats, historique, adresses
│   ├── Kuma/                Connexion WebSocket, session, erreurs,
│   │                        données d'aperçu
│   ├── DesignSystem/        Couleurs, typographie, composants
│   ├── Models/              Thème et couleurs d'accent
│   ├── Services/            Trousseau, widget, arrière-plan, préférences
│   ├── Utilities/           Version, dates en français
│   ├── Views/               Connexion, Sondes, Fiche, Événements, Réglages
│   └── Resources/           Icône et couleur d'accent
├── Widget/                  Widget « État des sondes »
├── Tests/
│   ├── DomainTests/         Tests du cœur (Linux et macOS)
│   ├── LiveTests/           Tests contre un vrai Uptime Kuma (Docker)
│   └── VigieTests/          Tests iOS de la couche app (simulateur)
├── scripts/
│   ├── check.sh             Format, syntaxe et tests du cœur
│   └── live-test.sh         Tests contre Uptime Kuma dans Docker
└── docs/
    ├── DESIGN.md            Design system, contrastes, écrans
    └── icon.svg             Source de l'icône
```

`Sources/Domain` et `Sources/Kuma` n'utilisent que Foundation et Observation :
SwiftPM les compile sous Linux pour les tests, et l'app les compile dans son
propre module. Le widget ne compile que quatre fichiers du domaine
(`MonitorState`, `StatusSnapshot`, `KumaFormat`, `VigieLink`) : ni réseau,
ni jeton.

## Fonctionnement

### Protocole

Uptime Kuma n'a pas d'API REST pour son tableau de bord : son interface web
dialogue en Socket.IO. Vigie fait de même, sur
`/socket.io/?EIO=4&transport=websocket` :

1. **Connexion** : `login` (identifiant, mot de passe, code 2FA) renvoie un
   jeton ; les fois suivantes, `loginByToken`.
2. **Données poussées** par le serveur : liste des sondes, maintenances,
   version, derniers battements de chaque sonde, disponibilités (24 h,
   30 jours, 1 an), temps de réponse moyen, certificats et domaines ; puis
   chaque nouveau battement, en direct.
3. **Requêtes** : `getMonitorBeats` (contrôles bruts), `getMonitorChartData`
   (agrégats, 2.x), `monitorImportantHeartbeatListPaged` (changements d'état,
   2.x), `pauseMonitor` et `resumeMonitor`.

Les deux versions diffèrent sur des détails gérés par Vigie : la 1.23
n'annonce pas qu'une connexion est requise et répond avant d'envoyer les
données ; la 2.x envoie les données avant de répondre et ne transmet plus
l'historique des changements d'état à la connexion.

### Session

`SessionStore` (`Sources/Kuma/SessionStore.swift`) tient la connexion au
premier plan :

- phases : en veille, connexion, en direct, hors ligne ;
- reconnexion automatique après 1, 2, 5, 10 puis 30 secondes, en gardant les
  dernières données à l'écran ;
- surveillance de la liaison (ping Socket.IO) pour détecter une connexion
  morte ;
- connexion fermée quand l'app passe en arrière-plan ;
- jeton refusé : retour à l'écran de connexion avec un message.

### Widget et arrière-plan

L'app écrit un instantané dans l'App Group à chaque changement d'état d'une
sonde, sinon toutes les deux minutes au plus, puis demande au widget de se
redessiner. En arrière-plan, une tâche `BGAppRefreshTask`
(`fr.arthurp.vigie.refresh`) ouvre une connexion brève, synchronise les
données, met à jour l'instantané et referme la connexion. iOS décide quand
elle s'exécute.

## Prérequis

### Pour compiler l'application

- macOS 14 ou ultérieur, Xcode 16 ou ultérieur (Xcode 26 pour l'effet Liquid
  Glass du bandeau de connexion).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) :

```bash
brew install xcodegen
```

### Pour les tests du cœur

- Swift 6.0 ou ultérieur, sous Linux ou macOS.
- Docker pour les tests contre un vrai Uptime Kuma (facultatif).

## Générer et lancer le projet sur macOS

```bash
xcodegen generate --spec project.yml
open Vigie.xcodeproj
```

Dans Xcode, choisir le schéma `Vigie`, un simulateur iPhone, puis `Cmd + R`.
Pour un iPhone personnel : choisir votre équipe dans « Signing &
Capabilities » pour les cibles `Vigie` et `VigieWidget`, en gardant la
capacité « App Groups » (`group.fr.arthurp.vigie`).

Pour essayer sans serveur, les aperçus SwiftUI (`#Preview`) utilisent un
serveur d'exemple (`Sources/Kuma/PreviewSamples.swift`).

## Tests

### Vérifications locales (Linux ou macOS)

`scripts/check.sh` enchaîne, sans Xcode :

1. le contrôle du format (`swift format lint --strict`, configuration
   `.swift-format`) ;
2. l'analyse syntaxique de chaque fichier Swift, écrans compris ;
3. la compilation et les tests du cœur (`swift test`).

```bash
./scripts/check.sh
# Corriger le format :
swift format format -i -r Sources Shared Widget Tests
```

Résultat du 3 décembre 2026 (Swift 6.4, Linux) : 147 tests, 0 échec. Ils
couvrent le protocole Socket.IO, le décodage des données d'Uptime Kuma 1.23
et 2.x, l'état du tableau de bord, les adresses, les formats, les réponses de
connexion, l'historique et les graphiques, l'instantané du widget, les liens
profonds et la session.

### Contre un vrai serveur Uptime Kuma

`scripts/live-test.sh` lance un Uptime Kuma jetable dans Docker (port
3911, base SQLite, compte créé pour l'occasion), y ajoute quelques sondes
(HTTP, port fermé, en pause, groupe et enfant), exécute `VigieLiveTests`,
puis supprime le conteneur.

```bash
./scripts/live-test.sh          # dernière 2.x
./scripts/live-test.sh 2.5.13   # version précise
./scripts/live-test.sh 1        # dernière 1.23
```

Ces 16 tests vérifient : connexion et mauvais mot de passe, jeton inconnu,
reprise de session et synchronisation, historique et graphiques, pages de
changements d'état, pause et reprise, fermeture, serveur injoignable,
mauvaise adresse, rafraîchissement en arrière-plan, et que seul le jeton est
gardé. Résultat du 3 décembre 2026 : 16/16 sur 2.5.13 et sur 1.23.17.

Sans Docker, on peut viser un serveur existant (un compte de test, pas le
vôtre : les tests ajoutent des sondes) :

```bash
VIGIE_LIVE_URL=http://127.0.0.1:3001 VIGIE_LIVE_USER=… VIGIE_LIVE_PASSWORD=… \
  swift test --filter VigieLiveTests
```

### Tests iOS

`Tests/VigieTests` (Swift Testing) couvre la couche propre à l'iPhone : liens
du widget et navigation, dates en français, persistance des réglages,
stockage de l'instantané du widget. Ils s'exécutent sur simulateur, sur
Codemagic ou dans Xcode (`Cmd + U`).

## Compilation Codemagic et installation avec SideStore

Le workflow `codemagic.yaml` produit deux IPA, sans certificat, profil ni
identifiant Apple stocké dans le dépôt. SideStore signe l'app sur l'iPhone
avec votre identifiant Apple.

- `Vigie-sidestore.ipa` (à essayer en premier) : signé « ad hoc » avec les
  entitlements de `Config/`. SideStore y lit le groupe d'apps à créer pour
  le widget, le rend unique avec l'identifiant de votre équipe et l'inscrit
  dans la clé `ALTAppGroups` d'Info.plist, que Vigie lit au démarrage.
- `Vigie-unsigned.ipa` : sans entitlements. Le widget ne reçoit alors aucune
  donnée ; tout le reste fonctionne.

### Configurer Codemagic

1. Pousser le dépôt sur GitHub (voir plus bas).
2. Dans Codemagic, ajouter l'application et sélectionner le dépôt.
3. Vérifier que `codemagic.yaml` est détecté.
4. Lancer le workflow « Vigie — build non signé (SideStore) ».
5. Récupérer `Vigie-sidestore.ipa` (ou `Vigie-unsigned.ipa`).

Le workflow installe XcodeGen, génère le projet, contrôle le format (sans
bloquer), exécute les tests du cœur (`swift test`) puis les tests iOS sur
simulateur, compile en Release sans signature, vérifie l'app et produit les
deux IPA.

### Installer avec SideStore

1. Installer SideStore sur l'iPhone selon sa documentation.
2. Télécharger `Vigie-sidestore.ipa` ; si SideStore le refuse, utiliser
   `Vigie-unsigned.ipa`.
3. L'ouvrir dans SideStore et lancer l'installation.
4. Si iOS le demande, faire confiance au développeur dans
   `Réglages > Général > VPN et gestion de l'appareil`.

Avec un identifiant Apple gratuit, la signature doit être renouvelée tous
les sept jours ; SideStore s'en charge selon sa configuration.

## Dépannage

| Message ou symptôme | Cause probable | Solution |
| --- | --- | --- |
| « Impossible de joindre le serveur » | Adresse, port, réseau, VPN | Ouvrir la même adresse dans Safari sur l'iPhone ; activer le VPN si le serveur est chez vous |
| « Aucun Uptime Kuma à cette adresse (erreur 404) » | Mauvais chemin, mauvais service | Utiliser l'adresse de la page d'accueil d'Uptime Kuma |
| « Le serveur refuse la connexion WebSocket » | Proxy sans WebSockets | Voir la configuration Nginx ci-dessous |
| « Connexion sécurisée impossible » | Certificat auto-signé, ou HTTPS sur un port HTTP | Certificat reconnu (Let's Encrypt), ou `http://` en local |
| Rien ne se passe avec une adresse locale | Accès au réseau local refusé | `Réglages > Confidentialité et sécurité > Réseau local > Vigie` |
| « Code de vérification incorrect » | Code expiré ou horloge décalée | Attendre le code suivant ; vérifier l'heure de l'iPhone |
| « Trop de tentatives » | Protection d'Uptime Kuma | Patienter une minute |
| Retour à l'écran de connexion | Mot de passe changé, jeton refusé | Se reconnecter |
| Widget « Connectez-vous dans Vigie » | Pas d'App Group (IPA non signé), ou app jamais ouverte | Installer `Vigie-sidestore.ipa`, ouvrir Vigie une fois |
| Widget « Données d'il y a … » | Pas de rafraîchissement en arrière-plan récent | Ouvrir Vigie ; garder « Actualisation en arrière-plan » activée |

Configuration Nginx minimale pour les WebSockets :

```nginx
location / {
    proxy_pass http://127.0.0.1:3001;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
}
```

## Limites connues

- **Préparé sous Linux.** La compilation iOS, les tests sur simulateur et
  l'IPA passent sur Codemagic, mais les aperçus SwiftUI n'ont jamais été
  affichés et aucun écran n'a encore été vu sur un iPhone.
- Le protocole Socket.IO d'Uptime Kuma n'est pas une API publique : une
  future version peut le changer. Les versions 1.23.17 et 2.5.13 sont
  vérifiées par les tests contre de vrais serveurs.
- Pas de notifications ; données en direct seulement quand l'app est
  ouverte ; le widget dépend du rythme de rafraîchissement choisi par iOS.
- Pas de certificats auto-signés, pas de portail d'authentification devant
  Uptime Kuma.
- Un seul serveur ; iPhone uniquement, en portrait.
- Aucun compte Apple, certificat ou profil n'a été créé ; l'installation se
  fait par SideStore ou Xcode.

## Publication sur GitHub

Le dépôt est privé : `https://github.com/arthur-pbty/Vigie`, branche `main`.

Codemagic y accède par une clé de déploiement en lecture seule
(« Codemagic (lecture seule) » dans les réglages du dépôt) : l'application a
été ajoutée par l'API de Codemagic, qui ne passe pas par l'intégration
GitHub. Pour couper cet accès, supprimer la clé dans GitHub
(`Settings > Deploy keys`).

Pour publier une évolution :

```bash
git add .
git commit -m "Description de l'évolution"
git push origin main
```

Puis lancer le workflow dans Codemagic. Vérifier avant chaque push qu'aucun
fichier local, certificat ou secret ne figure dans `git status`
(`.gitignore` exclut déjà le projet Xcode généré, les IPA et les dossiers de
build).
