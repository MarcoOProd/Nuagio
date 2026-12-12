# Nuagio

Jeu de cartes multijoueur en ligne pour Roblox, de 2 à 8 joueurs.
Sur des îles flottantes, chaque joueur récolte des cristaux cachés sous les nuages. Le but est de finir avec **le moins de points possible**.

Tout le visuel (cartes, îles, nuages, cristaux) est construit avec des éléments Roblox de base. Il n'y a aucune image externe.

---

## 1. Ce qu'il te faut (une seule fois)

1. **Un compte Roblox** et **Roblox Studio** : https://create.roblox.com/ (bouton « Start Creating »).
2. **Visual Studio Code** (l'éditeur de code) : https://code.visualstudio.com/
3. **GitHub Desktop** (pour récupérer le code sans ligne de commande) : https://desktop.github.com/

## 2. Récupérer le code sur ton ordinateur

1. Ouvre GitHub Desktop et connecte-toi avec ton compte GitHub.
2. Menu **File > Clone repository**, choisis `MarcoOProd/Nuagio`, puis **Clone**.
3. Quand une nouvelle version est publiée sur GitHub, clique simplement sur **Fetch origin** puis **Pull origin**.

## 3. Installer Rojo (le pont entre les fichiers et Roblox Studio)

1. Ouvre VS Code, puis **File > Open Folder** et choisis le dossier `Nuagio` cloné à l'étape 2.
2. Va dans l'onglet **Extensions** (icône des 4 carrés à gauche), cherche **Rojo** (éditeur : *evaera*) et clique sur **Install**.
3. Appuie sur `Ctrl+Shift+P` (ou `Cmd+Shift+P` sur Mac), tape **Rojo: Open menu** et valide.
4. Dans le menu Rojo, clique sur **Install Roblox Studio plugin** (à faire une seule fois).
5. Toujours dans ce menu, clique sur **default.project.json** pour démarrer la synchronisation. Un message indique que Rojo écoute sur le port `34872`.

## 4. Synchroniser dans Roblox Studio

1. Ouvre Roblox Studio et crée un nouveau jeu avec le modèle **Baseplate**.
2. Onglet **Plugins** > **Rojo** > bouton **Connect**.
3. Les scripts apparaissent dans `ServerScriptService > Server`, `ReplicatedStorage > Shared` et `StarterPlayer > StarterPlayerScripts > Client`.
4. Garde VS Code ouvert avec Rojo démarré : chaque modification des fichiers est envoyée automatiquement dans Studio.

> Attention : modifie le code dans VS Code, pas dans Studio. Rojo écrase les scripts de Studio avec ceux des fichiers.

## 5. Tester

- **Seul avec des bots** : bouton **Play** (F5). Clique sur « Partie rapide » : après 10 secondes, les places vides sont prises par des bots.
- **À plusieurs** : onglet **Test** > section *Clients and Servers*, choisis **2 Players** (ou plus) puis **Start**. Une fenêtre s'ouvre par joueur. L'un crée une table, l'autre clique sur « Rejoindre ».

### Activer la sauvegarde (mode classé)

Les points de classement et les dos de cartes sont sauvegardés avec les **DataStores** de Roblox. Pour qu'ils marchent aussi pendant tes tests dans Studio :

1. Publie le jeu une première fois (étape 6 ci-dessous).
2. Dans Studio : onglet **Accueil** > **Paramètres du jeu** (Game Settings) > **Sécurité**.
3. Active **Autoriser l'accès de Studio aux services API** (Enable Studio Access to API Services), puis **Enregistrer**.

Sans ce réglage, le jeu fonctionne quand même, mais la progression est perdue à la fin du test : un message rouge le signale dans l'onglet Classé.

### Tester le mode classé et les invitations

- **Classé seul dans Studio** : dans Studio uniquement, les places vides d'une partie classée sont prises par des bots après 15 secondes, pour que tu puisses tester seul. Sur le vrai jeu publié, il faut au moins 2 vrais joueurs. Tu peux couper ça dans `Config.luau` (`RANKED_BOTS_IN_STUDIO`).
- **Inviter un joueur du même serveur** : avec **Test > 2 Players**, crée une table avec le joueur 1. Dans la colonne « Inviter », clique sur **Inviter** à côté du joueur 2. Le joueur 2 reçoit une fenêtre « Rejoindre ».
- **Code de table** : chaque table a un code de 4 lettres. Un ami sur le même serveur le tape dans « Rejoindre avec un code ».
- **Inviter des amis Roblox** : ce bouton ouvre la fenêtre d'invitation de Roblox. Il ne fonctionne que sur le **jeu publié**, lancé depuis Roblox et pas depuis Studio. L'ami qui accepte arrive directement à ta table, même s'il atterrit d'abord sur un autre serveur.

### Lire les idées et les bugs des joueurs

L'onglet **Idées & bugs** permet aux joueurs d'envoyer une idée ou de signaler un bug (500 caractères maximum, un message par minute, texte vérifié par le filtre de Roblox). Les messages sont sauvegardés dans un DataStore.

**Pour les lire :** lance le jeu publié avec ton compte (ou fais Play dans Studio) et ouvre l'onglet **Idées & bugs**. Comme tu es le créateur du jeu, une colonne « Messages des joueurs » s'affiche à droite, et toi seul la vois. Tu peux y marquer un message comme **Traité** ou le **Supprimer**. Pour donner ce droit à quelqu'un d'autre, ajoute son UserId Roblox dans `ADMIN_USER_IDS` (`src/shared/Config.luau`).

> Dans Studio, tout le monde est administrateur pour faciliter les tests. Il faut aussi avoir activé l'accès aux API (voir plus haut), sinon les messages ne durent que le temps du test.

### Boutique Robux et passe de saison

Tout ce qui se vend est **décoratif** : dos de cartes, thèmes de grille et effets d'animation. Rien ne donne d'avantage pour gagner. Les **émotes** sont gratuites pour tout le monde pendant les parties.

Les objets et leurs prix sont dans `src/shared/Cosmetics.luau`. Tant qu'un objet a `productId = 0`, son bouton affiche « bientôt disponible ». Pour le mettre en vente :

1. Publie le jeu, puis va sur https://create.roblox.com/ > **Créations** > ton jeu.
2. Menu de gauche **Monétisation** > **Produits pour développeurs** > **Créer un produit pour développeurs**.
3. Donne-lui le nom de l'objet (par ex. « Dos Galaxie ») et le **même prix** que dans `Cosmetics.luau`, puis enregistre.
4. Copie le **numéro du produit** (Product ID) et colle-le à la place du `0` dans `productId`, sur la ligne de l'objet. Exemple : `{ id = "galaxie", category = "back", price = 75, productId = 1234567890 },`
5. Recommence pour chaque objet.

**Tester les objets payants gratuitement :** ton compte (créateur du jeu) a automatiquement tous les objets de la boutique et toute la piste premium, sans payer. Dans Roblox Studio, c'est pareil pour tout le monde. Pour donner cet accès à un autre testeur, ajoute son **UserId** dans `TESTER_USER_IDS` (`src/shared/Config.luau`), par exemple `{ 12345678 }`. Le UserId est le numéro dans l'adresse de son profil Roblox : `roblox.com/users/12345678/profile`. Pour le retirer, efface le numéro. Pour voir la boutique comme un vrai joueur, mets `ADMINS_UNLOCK_ALL = false`.

**Dos de cartes animés :** les dos de la boutique et de la saison bougent : galaxie qui tourne avec des étoiles qui scintillent, arc-en-ciel qui défile, bulles de lave, pétales, neige, aurore et reflets de glace. Tout est dessiné par le jeu, sans image.

**Mettre ta propre image sur un dos (facultatif) :** une vraie illustration, par exemple une galaxie peinte, rend encore mieux. L'animation (étoiles, reflets) se joue par-dessus.

1. Prépare une image verticale (environ 512 x 712 pixels, en PNG ou JPG).
2. Dans Studio : menu **Affichage** > **Gestionnaire de ressources** (Asset Manager) > bouton **Importer** (Bulk Import), puis choisis ton image. Roblox la vérifie, ce qui prend quelques minutes.
3. Clic droit sur l'image importée > **Copier l'ID de la ressource** (Copy Asset ID).
4. Dans `src/shared/Cosmetics.luau`, sur la ligne du dos (par ex. `galaxie`), remplace `image = ""` par `image = "rbxassetid://TON_NUMERO"`.

N'utilise que des images que tu as créées ou que tu as le droit d'utiliser.

**Passe de saison premium :**

1. **Monétisation** > **Passes** > **Créer un passe**, nomme-le « Passe de saison » et ajoute une image.
2. Ouvre le passe, va dans **Ventes**, active **Article en vente** et mets le prix (199 dans `Cosmetics.luau`, à changer si tu veux).
3. Copie le **numéro du passe** (Pass ID) et colle-le dans `passId`, dans la partie `Cosmetics.SEASON`.

**Fonctionnement :** chaque partie rapporte de l'XP de saison (+30, +20 si tu gagnes, +10 en classé). Il y a 10 niveaux. La piste gratuite donne 3 objets et la piste premium 7. Les achats sont enregistrés dans le profil du joueur et Roblox ne prélève les Robux qu'une fois l'objet bien sauvegardé. Dans Studio, les achats sont simulés : aucun Robux n'est dépensé.

Pour une nouvelle saison, change `id` (par ex. `"s2"`), `name` et les récompenses dans `Cosmetics.SEASON`. L'XP de chaque joueur repart alors de zéro, mais les objets déjà gagnés restent.

### Sons et musique

Le jeu contient 11 sons et une musique d'ambiance de 32 secondes en boucle. Ils ont été **créés spécialement pour Nuagio**, donc aucun problème de droits. Les fichiers sont dans `assets/sounds/`. Roblox demande de les importer une fois :

1. Dans Studio : **Affichage** > **Gestionnaire de ressources** > **Importer** (Bulk Import), puis sélectionne tous les fichiers `.ogg` du dossier `assets/sounds`.
2. Attends la fin de la vérification par Roblox, qui prend quelques minutes.
3. Pour chaque son : clic droit > **Copier l'ID de la ressource**, puis colle-le dans `src/shared/Config.luau`, dans `Config.SOUNDS`, sous la forme `"rbxassetid://123456789"`. Le fichier `flip.ogg` va sur la ligne `flip`, et ainsi de suite. Colle `music.ogg` dans `Config.MUSIC`.

Tant qu'un son est vide (`""`), il est simplement muet, sans erreur. Les joueurs peuvent couper les sons et la musique avec les boutons du menu, et leur choix est retenu. Pour changer les sons, modifie `tools/make_sounds.py` puis lance `python3 tools/make_sounds.py`.

### Tutoriel

Les nouveaux joueurs voient une fenêtre « Première fois sur Nuagio ? ». Le tutoriel est une manche contre un bot guide, sans minuteur, avec une bulle qui explique quoi faire à chaque étape. On peut le rejouer à tout moment avec le bouton **Tutoriel** en haut à gauche du menu.

### Tester sur téléphone et tablette

L'interface s'adapte à la taille de l'écran. Elle évite l'encoche des téléphones et les boutons Roblox, et passe en mode paysage sur mobile. Pour vérifier :

1. Dans Studio, onglet **Test** > bouton **Appareil** (Device), ou l'icône de téléphone au-dessus de la vue 3D.
2. Choisis par exemple **iPhone 14** ou **Samsung Galaxy S22** et mets l'appareil en **paysage**.
3. Lance **Play** et vérifie le menu, une partie et la boutique. Les clics de la souris simulent le doigt.
4. Teste aussi une **tablette** (iPad) et un **petit écran** (iPhone SE).

### Jouer à la manette et sur console (Xbox, PlayStation)

Le jeu se joue entièrement à la manette :

| Bouton (Xbox / PlayStation) | Action |
|---|---|
| Croix directionnelle ou stick gauche | Passer d'un bouton ou d'une carte à l'autre (cadre jaune) |
| A / Croix | Valider (cliquer) |
| X / Carré | Piocher |
| Y / Triangle | Prendre la carte de la défausse |
| B / Rond | Défausser la carte piochée (ou Annuler) |
| LB / RB (L1 / R1) | Onglet précédent / suivant dans le menu |
| Stick droit | Faire défiler les listes (règles, historique...) |

Une barre en bas de l'écran rappelle les boutons, avec les icônes de la manette du joueur. Sur console, l'interface est agrandie pour la télé, garde une marge sur les bords (zone sûre des téléviseurs) et la fenêtre de discussion est masquée, comme le recommande Roblox.

**Tester dans Studio** : branche une manette Xbox ou PlayStation sur ton PC et lance **Play** : dès que tu touches la manette, la sélection apparaît. Pour voir l'affichage télé : onglet **Test** > **Appareil** > **Xbox One** (ou une télé 1080p).

**Publier sur console** : sur le Creator Dashboard, ouvre ton jeu > **Configure** > **Places/Settings** et coche **Console** dans les appareils autorisés. Roblox demande aussi de remplir le **questionnaire de classification** (Maturity & Compliance) pour les jeux sur console.

### Profil et statistiques

L'onglet **Profil** affiche l'avatar du joueur, son rang, son niveau de saison, son dos de carte, 12 statistiques (parties, victoires et pourcentage, séries, manches, score moyen par manche, meilleure manche, meilleur total, colonnes alignées, fins de manche réussies, parties et victoires classées) et l'historique des 10 dernières parties. Tout est sauvegardé avec le profil (DataStore).

### Reconnexion en cours de partie

Si un joueur perd la connexion ou ferme le jeu pendant une partie, sa place est gardée **2 minutes** (`Config.RECONNECT_TIME`). Un bot joue pour lui en attendant et les autres voient « (déconnecté) » à côté de son nom. S'il était le seul humain, la partie se met en pause.

- S'il revient sur le **même serveur**, il retrouve sa partie directement.
- S'il arrive sur un **autre serveur**, le jeu le renvoie vers sa partie (MemoryStoreService + téléportation). La téléportation ne marche que dans le jeu publié, pas dans Studio.
- Passé le délai, le bot garde la place. En classé, cela compte comme un abandon (`-15` points). Le bouton **Quitter** reste un abandon immédiat.

**Tester** : le plus fiable est le jeu publié. Lance une partie, quitte le jeu avec le menu Roblox (pas avec le bouton Quitter de la table), puis rejoins le jeu dans les 2 minutes. Dans Studio (**Test** > **Clients and Servers**), fermer la fenêtre d'un joueur montre bien le bot qui prend le relais et « (déconnecté) », mais Studio ne permet pas toujours de revenir avec le même joueur de test.

## 6. Publier le jeu

1. **File > Publish to Roblox**, donne le nom « Nuagio » et une description.
2. Sur https://create.roblox.com/ > ton jeu > **Configure** : ajoute une icône et des miniatures, puis passe le jeu en **Public** quand tu es prêt.
3. Après chaque mise à jour du code : resynchronise avec Rojo, puis **File > Publish to Roblox** à nouveau.

---

## Règles de Nuagio

- Chaque joueur a **12 cristaux cachés** posés en grille (4 colonnes × 3 lignes) et en retourne **2** au début de la manche. Celui dont les deux cartes valent le plus commence.
- Le paquet compte **165 cartes**, de **-3 à 12** : 3 cartes -3, 3 cartes -2, 16 cartes 0 (dont 6 Prismes), et 11 cartes pour chacune des autres valeurs (-1 et 1 à 12).
- À ton tour, tu **pioches** une carte ou tu prends celle du dessus de la **défausse**, puis :
  - tu **remplaces** l'une de tes cartes (cachée ou visible) et l'ancienne part à la défausse,
  - ou, seulement si la carte vient de la pioche, tu la **défausses** et tu **retournes** une de tes cartes cachées.
- **Colonne alignée** : quand les 3 cartes d'une colonne sont visibles et identiques, la colonne disparaît (0 point).
- Quand un joueur a retourné toutes ses cartes, chacun des autres joue **un dernier tour**. Ensuite, on révèle tout et on compte.
- La partie s'arrête quand un joueur atteint **100 points**. Le plus petit total gagne.

### Chat rapide

En partie, le bouton **Chat** (ou **LB / L1** à la manette) ouvre 12 phrases toutes faites (« Bien joué ! », « On en refait une ? »...). Elles s'affichent dans une bulle au-dessus du joueur. Il n'y a aucun texte libre : c'est sans risque pour les jeunes joueurs, comme les émotes. Les phrases se modifient dans `Cosmetics.QUICK_CHAT`.

### Défis quotidiens

Chaque jour, 3 défis (les mêmes pour tous les joueurs) tirés dans une liste de 10 : jouer 3 parties, gagner, aligner 3 colonnes, faire une manche à 5 points ou moins, utiliser des cartes Voleur ou Bombe... Chaque défi réussi donne de **40 à 90 XP de saison**, avec un message à la fin de la partie. Ils se voient dans l'onglet **Saison** > **Défis du jour** et changent à minuit (heure de Paris en hiver, 1 h du matin en été). La liste et les récompenses sont dans `src/shared/Challenges.luau`.

### Modes de jeu

Le mode se choisit dans l'onglet **Jouer** (flèches < >) pour la partie rapide et les tables créées. L'hôte d'une table peut aussi le changer avant de lancer. Le mode classé se joue toujours en grille classique, en plusieurs manches jusqu'à 100 points. Tous les réglages sont dans `src/shared/Modes.luau`.

| Mode | Grille | Rythme | Fin de partie |
|---|---|---|---|
| Classique | 4 x 3 (12 cartes), 2 retournées | 30 s par tour | 1 manche |
| Partie éclair | 3 x 3 (9 cartes), 2 retournées | 15 s par tour | 1 manche |
| Grande grille | 6 x 3 (18 cartes), 3 retournées | 35 s par tour | 1 manche |
| Stealer & Bomber | 4 x 3, avec 15 Voleurs et 15 Bombes dans la pioche | 35 s par tour | 1 manche |
| Classé (pas dans le menu) | 4 x 3 (12 cartes), 2 retournées | 30 s par tour | 100 points |

**Stealer & Bomber** : les cartes spéciales sont mélangées dans la pioche après la distribution, elles n'arrivent donc jamais dans une grille. Quand tu en pioches une :

- **Voleur** : choisis une carte **visible** d'un adversaire, puis la carte de ta grille que tu lui donnes en échange. Les deux cartes sont retournées face visible.
- **Bombe** : choisis n'importe quelle carte d'un adversaire (cachée ou visible) : elle devient un **12** visible.
- Tu peux aussi cliquer **Ne pas l'utiliser** : la carte spéciale quitte la partie et tu retournes une de tes cartes cachées.

Les bots savent jouer ces cartes (la Bombe vise le joueur le mieux placé, le Voleur prend la carte qui les arrange le plus).

### Variantes propres à Nuagio

Ce sont des propositions de départ, faciles à changer dans `src/shared/Config.luau` :

- **Prisme** (6 cartes) : vaut 0 point et compte comme n'importe quelle valeur pour aligner une colonne.
- **Pari du Voyageur** : celui qui termine la manche prend **+20 points** s'il n'a pas strictement le plus petit score de la manche.

### Mode classé et récompenses (proposition à valider)

- Les parties classées se jouent à 4 au maximum, entre vrais joueurs.
- Ta place rapporte des points : **+30** pour le 1er, puis de moins en moins jusqu'à **-10** pour le dernier. Abandonner coûte **-15**.
- Il y a 9 rangs : Fer (0), Bronze (100), Argent (200), Or (350), Platine (500), Diamant (700), Émeraude (950), Master (1250) et Grand Master (1600 points).
- Chaque rang atteint débloque un **dos de carte** à équiper dans l'onglet Collection. Tes adversaires le voient sur tes cartes. Si tu redescends de rang, tu gardes le dos débloqué.
- Un **Top 10** s'affiche dans l'onglet Classé.

Tout se règle dans `src/shared/Ranks.luau`.

## Fonctionnement en ligne

- **Menu** : 8 onglets, Jouer, Classé, Profil, Saison, Boutique, Collection, Règles et Idées & bugs.
- **Émotes gratuites** pendant les parties (bulles au-dessus des joueurs).
- **Tables** : « Partie rapide » (4 places, complétée par des bots au bout de 10 secondes) ou table de 2 à 8 places, publique ou privée. L'hôte y invite des amis, ajoute des bots et lance la partie.
- **Animations** : les cartes se retournent, la carte piochée vole jusqu'au centre puis jusqu'à ta grille, l'ancienne carte part vers la défausse, et les colonnes alignées éclatent en éclats de cristal.
- **Serveur seul juge** : toute la logique tourne sur le serveur. Les clients ne voient jamais les cartes cachées des autres.
- **Minuteurs** : 30 secondes par tour. Si un joueur ne joue pas, le serveur joue à sa place. Si un joueur quitte, un bot le remplace. S'il est juste déconnecté, il a 2 minutes pour revenir.

## Organisation du code

| Dossier | Dans Roblox | Rôle |
|---|---|---|
| `src/shared/Config.luau` | ReplicatedStorage.Shared | Réglages : paquet, scores, minuteurs, noms des bots |
| `src/shared/Rules.luau` | ReplicatedStorage.Shared | Règles du jeu (logique pure, testable) |
| `src/shared/Bot.luau` | ReplicatedStorage.Shared | Intelligence des bots |
| `src/shared/Remotes.luau` | ReplicatedStorage.Shared | Création des RemoteEvents |
| `src/shared/Modes.luau` | ReplicatedStorage.Shared | Modes de jeu : éclair, grande grille, Stealer & Bomber |
| `src/shared/Challenges.luau` | ReplicatedStorage.Shared | Défis quotidiens |
| `src/shared/Cosmetics.luau` | ReplicatedStorage.Shared | Boutique, thèmes, effets, émotes, passe de saison |
| `src/shared/Ranks.luau` | ReplicatedStorage.Shared | Rangs, points de classement, dos de cartes |
| `src/server/ShopService.luau` | ServerScriptService.Server | Achats Robux et passe de saison (MarketplaceService) |
| `src/server/FeedbackStore.luau` | ServerScriptService.Server | Idées et bugs des joueurs (filtre, anti-spam, DataStore) |
| `src/server/ProfileStore.luau` | ServerScriptService.Server | Sauvegarde des profils (DataStore) et Top 10 |
| `src/server/RoomManager.luau` | ServerScriptService.Server | Tables, matchmaking, lancement |
| `src/server/GameSession.luau` | ServerScriptService.Server | Partie en cours, minuteurs, bots |
| `src/server/Reconnect.luau` | ServerScriptService.Server | Reconnexion vers le bon serveur (MemoryStore) |
| `src/server/World.luau` | ServerScriptService.Server | Décor des îles flottantes |
| `src/client/Main.client.luau` | StarterPlayerScripts.Client | Interface : menu, salon, table de jeu |
| `src/client/Gamepad.luau` | StarterPlayerScripts.Client | Manette et console : sélection, raccourcis, aide |
| `src/client/Sfx.luau` | StarterPlayerScripts.Client | Sons et musique |
| `src/client/BackAnim.luau` | StarterPlayerScripts.Client | Dos de cartes animés |
| `src/client/Animator.luau` | StarterPlayerScripts.Client | Animations des cartes |

## Tests des règles (facultatif)

Les règles et les bots se testent hors de Roblox avec le programme [Luau](https://github.com/luau-lang/luau/releases) :

```bash
tests/run.sh chemin/vers/luau
```

Le test simule aussi 60 parties complètes entre bots, de 2 à 8 joueurs.
