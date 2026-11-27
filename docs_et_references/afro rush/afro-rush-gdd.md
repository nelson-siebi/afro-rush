# Comment utiliser ce document

Ce document décrit **tout Afro Rush** : le jeu, sa création, son lancement et sa vie après la sortie. Il sert de **référence commune** pour toi et pour les agents IA (Claude, Gemini, Antigravity…) qui t'aident à le construire.

**C'est un document vivant. Rien n'y est figé.** Chaque décision porte un statut :

| Statut | Signification | Qui peut le changer |
|---|---|---|
| <span class="ok">Validé</span> | Décidé par le propriétaire du projet | Le propriétaire seulement (un agent peut proposer un changement) |
| <span class="todo">À valider</span> | Proposition par défaut, cohérente avec le reste | Toi ou un agent, après test ou meilleure idée |
| <span class="later">Plus tard</span> | Prévu pour une version suivante | Reprogrammable à tout moment |

## Règles pour les agents IA

1. **Lire avant d'agir.** Avant de travailler sur une partie, l'agent lit la section correspondante et le glossaire.
2. **Proposer, ne pas imposer.** Si l'agent pense qu'un choix peut être amélioré (règle, valeur, technique), il le propose avec une raison courte, un avantage et un inconvénient. Il ne modifie jamais un point <span class="ok">Validé</span> sans accord.
3. **Mettre à jour le document.** Quand un changement est accepté, l'agent modifie le fichier source (`afro-rush-gdd.md`), ajoute une ligne au **journal des modifications** (annexe A), puis régénère le PDF.
4. **Rester cohérent.** Un changement dans une partie (par exemple la vitesse des voitures) doit être répercuté partout où il compte (données, tests, équilibrage).
5. **Signaler les manques.** Une information absente se note comme question ouverte en annexe B, sans être inventée en silence.

## Format de proposition d'un agent

> - **Proposition :** ce qui change, en une phrase.
> - **Section concernée :** numéro et titre.
> - **Pourquoi :** le problème rencontré ou le gain attendu.
> - **Avantages / inconvénients :** une ligne chacun.
> - **Impact :** autres sections, données ou tâches touchées.

# 1. Vision et identité

## 1.1 Le pitch

**Afro Rush est un jeu de course arcade réaliste avec des bonus de combat, jouable seul ou à plusieurs, sur place ou en ligne, où les joueurs progressent, créent leurs propres circuits et vivent une vraie communauté. Il a une identité africaine forte, et il est ouvert au monde.**

Sous-titre possible : *Afro Rush: World Circuit*. <span class="todo">À valider</span>

## 1.2 Décisions déjà prises

| Sujet | Décision | Statut |
|---|---|---|
| Nom de travail | Afro Rush (à vérifier sur les stores et pour les marques déposées) | <span class="ok">Validé</span> |
| Style | Réaliste, façon Blur, identité africaine et mondiale | <span class="ok">Validé</span> |
| Moteur | Unity 6, rendu URP (multiplateforme) ; HDRP envisageable plus tard pour une version PC haut de gamme | <span class="ok">Validé</span> |
| Première version | Android et PC (Windows) | <span class="ok">Validé</span> |
| Plateformes suivantes | Web, puis iPhone | <span class="ok">Validé</span> |
| Multijoueur local | Écran partagé (PC, web, tablette) et Wi-Fi local (téléphones) | <span class="ok">Validé</span> |
| Multijoueur à distance | En ligne, solo ou à plusieurs, cross-play | <span class="ok">Validé</span> |
| Argent sur mobile | Monnaie virtuelle uniquement, aucune redirection vers le site web | <span class="ok">Validé</span> |
| Argent réel | Uniquement sur le web, plus tard, avec licence, vérification d'identité, interdiction aux mineurs et anti-triche | <span class="ok">Validé</span> |
| Monétisation | Voitures et skins, pass de saison, publicités optionnelles | <span class="ok">Validé</span> |

## 1.3 Public cible

- **Cœur de cible :** joueurs de 16 à 30 ans en Afrique francophone et anglophone, surtout sur Android, avec des téléphones d'entrée et de milieu de gamme. <span class="todo">À valider</span>
- **Cible secondaire :** joueurs PC dans le monde entier qui aiment les jeux de course arcade et compétitifs.
- **Cible communautaire :** créateurs de contenu (TikTok, YouTube), clubs, organisateurs de tournois locaux.

## 1.4 Les six piliers

1. **Courses et combat :** une conduite arcade nerveuse, nitro, drift et bonus offensifs et défensifs.
2. **Jouer partout, avec tout le monde :** solo, local, en ligne, cross-play et progression synchronisée.
3. **Progression :** niveaux, monnaie, voitures à débloquer et à améliorer.
4. **Compétition :** classements, tournois, saisons, défis avec mise.
5. **Création :** éditeur de pistes, règles personnalisées, salons privés rejoignables par code.
6. **Communauté :** vocal, stickers, messages privés, profils, amis, clubs, fil social.

## 1.5 Ce qui rend Afro Rush unique

- **Des circuits inspirés de villes africaines** (Douala, Lagos, Abidjan, Le Caire, Le Cap…) à côté de villes mondiales. Presque aucun grand jeu de course ne le propose.
- **Une bande-son afrobeats, makossa, amapiano et électro** créée avec des artistes locaux, sous accord.
- **Pensé pour les connexions faibles :** mode hors ligne, mode économie de données, courses contre des fantômes.
- **Des petits prix adaptés au pouvoir d'achat local**, payables en Mobile Money sur la version PC.

## 1.6 Hors périmètre (pour éviter de s'éparpiller)

- Pas de vraies marques de voitures sans licence : voitures et marques fictives.
- Pas de « payer pour gagner » : l'argent achète l'apparence et du temps, jamais la victoire.
- Pas d'argent réel sur mobile.


# 2. Game Design Document (GDD)

## 2.1 La boucle de jeu

1. Le joueur **choisit un mode** (course rapide, carrière, en ligne, local, tournoi, salon privé).
2. Il **choisit ou personnalise sa voiture** dans le garage.
3. Il **court** : il ramasse des bonus, attaque, se défend et utilise la nitro.
4. Il **gagne** de l'XP, des pièces, des fans et parfois des objets.
5. Il **améliore ou débloque** des voitures et des apparences.
6. Il **partage** : replays, classements, profil, fil social. Puis il recommence.

## 2.2 Conduite <span class="todo">À valider</span>

- **Style arcade réaliste :** les voitures ont du poids et des sensations crédibles, mais restent faciles à prendre en main. Pas de simulation pure.
- **Drift :** déclenché au frein à main ou par un coup de frein dans un virage. Un drift long remplit la jauge de nitro.
- **Nitro :** une jauge qui se remplit en driftant, en frôlant des adversaires et en sautant. Elle s'utilise par impulsions ou d'une traite.
- **Sauts et aspiration :** rouler derrière un adversaire donne un léger gain de vitesse (aspiration).
- **Collisions :** chocs physiques crédibles. Une voiture trop endommagée (barre de santé à zéro) est « détruite » et réapparaît 2 secondes plus tard, un peu en arrière.
- **Aides à la conduite :** freinage assisté et direction assistée, activables, surtout pour les débutants et le tactile.
- **Contrôles :**
    - **PC :** clavier ou manette.
    - **Android :** tactile (boutons ou inclinaison au choix) et manette Bluetooth.

## 2.3 Bonus de combat

Les bonus sont ramassés sur la piste (boîtes lumineuses). Le joueur peut en porter **3 à la fois**. <span class="todo">À valider</span>

| Bonus | Effet | Utilisation | Version |
|---|---|---|---|
| **Éclair** | Projectile qui file vers l'avant et touche le premier adversaire | Vers l'avant | V1 |
| **Bouclier** | Protège contre une attaque pendant 6 s | Défensif | V1 |
| **Mine** | Posée derrière soi, explose au contact | Vers l'arrière | V1 |
| **Onde de choc** | Repousse toutes les voitures proches | Autour de soi | V1 |
| **Nitro boost** | Accélération immédiate de 3 s | Soi-même | V1 |
| **Fusée tête chercheuse** | Suit le joueur devant soi | Vers l'avant | Plus tard |
| **Réparation** | Rend 50 % de santé | Soi-même | Plus tard |
| **Brouilleur** | Brouille l'interface de l'adversaire visé pendant 3 s | Ciblé | Plus tard |

**Règles d'équilibrage :**
- Les joueurs à l'arrière reçoivent un peu plus souvent des bonus offensifs (pour garder les courses serrées).
- Chaque bonus offensif a une **parade** (bouclier, esquive, tir vers l'arrière).
- Les valeurs exactes (dégâts, durées, fréquence) sont dans la section 3 et s'ajustent après les tests.

## 2.4 Modes de jeu

| Mode | Description | Joueurs | Version |
|---|---|---|---|
| **Course rapide** | Une course contre l'IA, circuit et voiture au choix | 1 | V1 |
| **Contre-la-montre** | Le meilleur temps, sans bonus, contre son fantôme ou celui des autres | 1 | V1 |
| **Carrière** | Une suite d'épreuves par ville, avec des boss régionaux | 1 | V1 (court) |
| **Écran partagé** | 2 à 4 joueurs sur le même PC, la même tablette ou le web | 2 à 4 | V1 (2 joueurs sur PC) |
| **Wi-Fi local** | Plusieurs téléphones sur le même réseau, sans internet | 2 à 8 | Plus tard |
| **En ligne rapide** | Recherche automatique d'adversaires de niveau proche | 2 à 8 | V1 |
| **Salon privé** | L'hôte choisit circuit et règles, les amis rejoignent avec un code | 2 à 8 | V1 |
| **Tournois** | Compétitions planifiées avec classement et récompenses | 8 à 64+ | Plus tard |
| **Élimination** | Le dernier de chaque tour est éliminé | 4 à 8 | Plus tard |
| **Mode hors ligne** | Carrière et courses contre l'IA sans internet, synchronisées au retour du réseau | 1 | V1 |

## 2.5 IA des adversaires

- Les adversaires suivent des **trajectoires de course** tracées sur chaque circuit, avec des variations pour ne pas rouler tous pareil.
- **Personnalités :** agressif (attaque souvent), défensif (garde ses boucliers), régulier (pilote propre).
- **Utilisation des bonus** selon la situation : tirer quand une cible est devant, poser une mine quand quelqu'un suit.
- **Difficulté :** facile, normal, difficile, plus une adaptation légère au niveau du joueur (sans tricher de façon visible).

## 2.6 Circuits

**V1 : 3 circuits** <span class="todo">À valider</span>

1. **Douala, port et Wouri :** route du port, pont sur le Wouri, quartiers animés, marchés illuminés la nuit.
2. **Une ville mondiale**, par exemple **Tokyo Néon** : avenues lumineuses, échangeurs, tunnels.
3. **Un circuit nature**, par exemple **Savane du Nord** : pistes rapides, poussière, coucher de soleil.

**Plus tard :** Lagos, Abidjan, Dakar, Le Caire, Le Cap, Nairobi, Kinshasa, Paris, New York, Rio, Dubaï…

**Règles de conception d'un circuit :**
- Un tour dure de 60 à 90 secondes ; une course standard fait 3 tours.
- Au moins 2 raccourcis risqués et 1 zone de drift longue.
- Les boîtes de bonus sont placées par groupes de 3 à 5, à 3 ou 4 endroits du tour.
- Chaque circuit existe en version jour et nuit, plus une variante pluie plus tard.
- Les lieux sont **inspirés** de vraies villes, pas copiés à l'identique (pas de bâtiments sous marque déposée).

## 2.7 Voitures

**V1 : 6 à 8 voitures, en 2 catégories** <span class="todo">À valider</span>

| Catégorie | Profil | Exemples (fictifs) |
|---|---|---|
| **Classe C (urbaines sportives)** | Agiles, faciles, moins rapides | Compacte sportive, berline tunée, hatchback de rallye |
| **Classe B (sportives)** | Plus rapides, plus exigeantes | Coupé sportif, muscle car, GT européenne |
| **Classe A** | Supersportives | Plus tard |
| **Classe S** | Hypercars | Plus tard |
| **Hors-piste** | SUV, buggy | Plus tard |

**Statistiques de chaque voiture (sur 10) :** vitesse max, accélération, maniabilité, résistance, nitro.

**Marques fictives** (exemples à affiner) : *Kora Motors* (Afrique de l'Ouest), *Baobab Performance*, *Sahel Racing*, *Neon Kaze* (Japon fictif), *Vantor* (Europe fictive).

## 2.8 Progression

- **Niveau du joueur (XP) :** de 1 à 50 pour la V1. Chaque niveau débloque une récompense (pièces, voiture, skin, sticker, fonctionnalité).
- **Pièces (monnaie douce) :** gagnées en jouant. Elles servent à acheter des voitures et des améliorations.
- **Diamants (monnaie premium) :** achetés avec de l'argent ou gagnés rarement. Ils servent aux skins, au pass et à gagner du temps. <span class="todo">À valider (nom de la monnaie)</span>
- **Fans :** la réputation. Gagnés en gagnant ou en faisant du spectacle (drifts, attaques réussies). Ils débloquent les ligues et la carrière.
- **Améliorations :** moteur, transmission, pneus, carrosserie, nitro, chacune sur 5 niveaux. Elles restent plafonnées par classe, pour que l'argent ne fasse pas gagner.
- **Déblocages par niveau** <span class="todo">À valider</span>
    - Niveau 5 : salons privés.
    - Niveau 10 : en ligne classé.
    - Niveau 15 : tournois.
    - Niveau 20 : éditeur de pistes.
    - Niveau 25 : création de clubs.

## 2.9 Compétitions, classements et saisons

- **Classements :** mondial, par pays, par ville, entre amis, par circuit (temps).
- **Ligues classées :** Bronze, Argent, Or, Platine, Diamant, Légende, avec un classement Elo ou MMR.
- **Saisons :** de 6 à 8 semaines. Pass de saison (piste gratuite et piste premium), remise à zéro partielle des ligues, nouveau circuit ou nouvelle voiture. <span class="later">Plus tard</span>
- **Tournois :** <span class="later">Plus tard</span>
    - **Officiels :** hebdomadaires, avec élimination directe ou points sur plusieurs courses.
    - **Sponsorisés :** lots réels offerts par des marques. Ce ne sont pas des paris.
    - **Communautaires :** organisés par des clubs ou des joueurs de haut niveau, avec règles personnalisées.
- **En tournoi, les voitures sont équilibrées par catégorie** pour garantir l'équité.

## 2.10 Éditeur de pistes et salons privés <span class="later">Plus tard (sauf salons privés en V1)</span>

- **Débloqué au niveau 20.**
- **Création par blocs :** routes droites, virages, rampes, tunnels, boucles, décors, boîtes de bonus, points de départ et checkpoints.
- **Thèmes :** ville africaine, ville néon, savane, désert, forêt.
- **Règles personnalisées :** nombre de tours, bonus autorisés ou non, classe de voitures, dégâts activés ou non, météo, heure.
- **Partage :** publication avec un code unique, notes et « j'aime », circuits populaires mis en avant.
- **Salon privé :** l'hôte crée une partie avec un code à 6 caractères ; les autres la rejoignent avec ce code.
- **Modération :** les noms et les décors sont filtrés, et un circuit peut être signalé.

## 2.11 Défis avec mise

- **Mobile (Android, iPhone) :** mises **uniquement en pièces virtuelles**, non convertibles en argent. <span class="ok">Validé</span>
- **Fonctionnement :** avant une course en salon privé, chaque joueur mise le même montant de pièces. Le gagnant remporte la cagnotte, moins une petite commission (par exemple 5 %) qui retire des pièces de l'économie.
- **Garde-fous :** plafond de mise par jour, mise réservée aux niveaux 10 et plus, détection des ententes (les mêmes joueurs qui se font gagner à tour de rôle).
- **Web, argent réel :** <span class="later">Plus tard</span>, seulement après :
    1. un avis juridique et une licence auprès des autorités compétentes ;
    2. la vérification d'identité (KYC) et de l'âge (18 ans et plus) ;
    3. un portefeuille séparé de l'argent virtuel ;
    4. un anti-triche renforcé et un historique complet ;
    5. l'accord des partenaires de paiement.
- **Aucune promotion de l'argent réel dans les applications mobiles.** <span class="ok">Validé</span>

## 2.12 Communication en course

- **Stickers et emotes :** une roue rapide, avec des stickers africains et universels, dont certains à gagner ou à acheter. V1.
- **Messages rapides :** phrases prédéfinies (« Bien joué ! », « Revanche ? »). V1.
- **Vocal :** dans le salon et l'équipe, activé par défaut seulement entre amis, coupé par défaut avec les inconnus. <span class="later">Plus tard</span>
- **Messages privés :** entre amis, avec filtre d'insultes. <span class="later">Plus tard</span>
- **Sécurité :** couper un joueur, le bloquer ou le signaler en un clic (voir section 12).

## 2.13 Réseau social intégré

- **Profil public** (si le joueur l'autorise) : pseudo, avatar, niveau, ligue, voitures favorites, records, trophées, circuits créés.
- **Amis :** ajout par pseudo ou par code, suggestions, statut en ligne.
- **Fil d'activité :** records battus, victoires en tournoi, nouveaux circuits, partage de replays. <span class="later">Plus tard</span>
- **Clubs :** de 30 à 50 membres, chat du club, classement entre clubs, guerres de clubs. <span class="later">Plus tard</span>
- **Confidentialité :** profil public, visible par les amis seulement, ou privé.

## 2.14 Mode faible connexion

- Carrière et courses contre l'IA **jouables hors ligne**.
- **Courses fantômes :** affronter l'enregistrement d'un autre joueur ne demande qu'un petit téléchargement.
- **Mode économie de données :** moins de mises à jour réseau, textures téléchargées à la demande.
- **Taille de l'application Android :** objectif de moins de 300 Mo à l'installation, avec du contenu téléchargeable ensuite. <span class="todo">À valider</span>


# 3. Données du jeu

Toutes les valeurs ci-dessous sont des **points de départ** <span class="todo">À valider</span>, à ajuster après les tests de jeu. Dans le projet Unity, elles vivent dans des fichiers de configuration (ScriptableObjects, ou JSON chargé depuis le serveur) pour être modifiées **sans recompiler le jeu**.

## 3.1 Voitures de la V1

| Voiture (fictive) | Classe | Vitesse | Accél. | Maniab. | Résist. | Nitro | Prix (pièces) |
|---|---|---|---|---|---|---|---|
| Kora Swift | C | 5 | 6 | 8 | 5 | 6 | Offerte |
| Sahel Hatch R | C | 6 | 7 | 7 | 5 | 5 | 8 000 |
| Baobab Street | C | 6 | 5 | 6 | 8 | 5 | 10 000 |
| Neon Kaze 86 | C | 7 | 6 | 8 | 4 | 6 | 15 000 |
| Vantor GT-S | B | 8 | 7 | 6 | 5 | 7 | 30 000 |
| Kora Thunder V8 | B | 9 | 8 | 4 | 7 | 6 | 40 000 |
| Baobab Coupé RS | B | 8 | 8 | 7 | 5 | 6 | 45 000 |
| Neon Kaze Spectre | B | 8 | 7 | 8 | 4 | 8 | 50 000 |

## 3.2 Bonus

| Bonus | Dégâts | Durée | Recharge / rareté | Notes |
|---|---|---|---|---|
| Éclair | 35 % de santé + ralentissement de 1 s | Instantané | Courant | Bloqué par le bouclier |
| Bouclier | — | 6 s | Courant | Absorbe 1 attaque |
| Mine | 40 % + tête-à-queue | Reste 20 s sur la piste | Courant | Visible quand on s'approche |
| Onde de choc | 20 % + projection | Rayon de 12 m | Rare | Annule les mines proches |
| Nitro boost | — | 3 s, +30 % de vitesse | Courant | Cumulable avec la nitro de la jauge |

## 3.3 Courbe d'XP et récompenses

- **XP pour passer du niveau n au niveau n+1 :** 500 + 150 × n (soit 650 XP au niveau 1, et environ 8 000 XP au niveau 50).
- **XP par course :** 100 de base, +50 pour la 1re place, +30 pour la 2e, +20 pour la 3e, +5 par attaque réussie, +2 par seconde de drift.
- **Pièces par course :** 200 de base × un multiplicateur de position (×2 à la 1re place, ×1,5 à la 2e, ×1,2 à la 3e), avec un bonus quotidien pour la première victoire.
- **Objectif de rythme :** un joueur régulier (environ 30 minutes par jour) débloque une nouvelle voiture de classe C tous les 2 ou 3 jours et une classe B toutes les 1 à 2 semaines.

## 3.4 Boutique (prix indicatifs)

| Article | Prix en diamants | Prix réel indicatif |
|---|---|---|
| Petit pack de diamants | 100 | 200 FCFA |
| Pack moyen | 300 (+20 offerts) | 500 FCFA |
| Grand pack | 650 (+80 offerts) | 1 000 FCFA |
| Skin commun / rare / épique | 80 / 200 / 450 | — |
| Pass de saison premium | 500 | Environ 1 000 FCFA |
| Pack de stickers | 60 | — |

Les prix réels suivent les grilles de prix de Google Play (et du web plus tard). Ils doivent être adaptés par pays.

# 4. Direction artistique et audio

## 4.1 Style visuel

- **Réaliste stylisé :** des voitures et des villes crédibles, avec une lumière forte et des couleurs riches, dans l'esprit de Blur.
- **Ambiance :** courses de nuit très lumineuses (néons, reflets, traînées des bonus) et courses de jour chaudes (soleil couchant, poussière, ciel orangé).
- **Identité africaine :** motifs textiles (wax, kente, bogolan) sur les skins, l'interface et les décors ; marchés, motos, peintures murales et architecture locale dans les villes.
- **Palette de l'interface :** fond très sombre, accents **orange solaire**, **vert émeraude** et **or**. <span class="todo">À valider</span>

## 4.2 Bonus et effets

Chaque bonus a une **couleur unique**, lisible même en pleine action : éclair bleu électrique, mine rouge, bouclier vert, onde de choc violette, nitro orange.

## 4.3 Interface (UI)

- **Lisible sur petit écran :** grands boutons, texte d'au moins 14 px sur mobile, contraste fort.
- **HUD de course :** position, tour, vitesse, jauge de nitro, emplacements de bonus, mini-carte, santé.
- **Langues :** français et anglais en V1 ; arabe, portugais, swahili et haoussa plus tard. <span class="todo">À valider</span>

## 4.4 Assets : d'où ils viennent

| Type | Source principale | Règle |
|---|---|---|
| Voitures | Packs Unity Asset Store ou Sketchfab sous licence commerciale, modifiés et rebaptisés | Jamais de logo ni de design de vraie marque |
| Villes et décors | Packs modulaires de ville et de nature, avec des éléments africains créés ou commandés | Vérifier la licence de chaque pack |
| Effets visuels | Packs d'effets URP et effets maison | — |
| Interface et icônes | Créées avec une IA d'image, puis retouchées | Garder les fichiers sources |
| Sons | Bibliothèques libres de droits sous licence commerciale | Garder les preuves de licence |
| Musique | Artistes africains, sous contrat écrit | Droits de jeu, de trailer et de streaming inclus |

Toutes les licences sont listées dans un fichier `LICENCES.md` du projet (voir section 12).

## 4.5 Audio

- **Musique :** afrobeats, amapiano, makossa et électro ; une playlist par ville ; musique dynamique qui monte en intensité au dernier tour.
- **Sons :** moteurs différents par classe, impacts lourds, son propre à chaque bonus, ambiance de chaque ville (foule, marché, klaxons).
- **Partenariats avec les artistes :** un titre dans le jeu en échange d'une mise en avant (crédit, profil d'artiste, événement). Contrat écrit obligatoire.

# 5. UX / UI : écrans et parcours

## 5.1 Liste des écrans de la V1

1. Écran de démarrage, puis création de compte ou connexion (invité possible).
2. Tutoriel interactif : conduite, drift, nitro, bonus (moins de 3 minutes).
3. **Accueil :** jouer, garage, carrière, en ligne, boutique, profil, amis, paramètres.
4. Sélection du mode, puis du circuit et de la voiture.
5. Garage : voitures, améliorations, personnalisation (couleurs, jantes, stickers).
6. Salon d'attente (en ligne ou privé), avec le code du salon et la liste des joueurs.
7. Course (HUD), puis pause.
8. Résultats : classement, XP, pièces, revanche, partage du replay.
9. Boutique, avec le pass de saison plus tard.
10. Profil, statistiques et trophées.
11. Amis et invitations.
12. Paramètres : contrôles, graphismes, son, langue, confidentialité, données.

## 5.2 Parcours d'un nouveau joueur

1. Le jeu s'ouvre et lance directement **une course de démonstration jouable** (accroche immédiate).
2. Tutoriel court, puis première victoire facile et récompense.
3. Création du compte (ou mode invité), choix du pseudo et de l'avatar.
4. Sa première voiture est offerte, et la carrière à Douala se débloque.
5. Au niveau 5, il découvre les salons privés et invite un ami.

## 5.3 Principes

- **Trois touches au maximum** pour lancer une course depuis l'accueil.
- Tous les écrans fonctionnent au **tactile, au clavier et à la manette**.
- **Graphismes réglables :** bas, moyen, élevé, plus un mode automatique selon l'appareil.


# 6. Architecture technique

## 6.1 Vue d'ensemble

| Couche | Choix proposé | Alternatives | Statut |
|---|---|---|---|
| Moteur | Unity 6 LTS, rendu URP | — | <span class="ok">Validé</span> |
| Langage | C# | — | <span class="ok">Validé</span> |
| Multijoueur temps réel | Photon Fusion 2 (prédiction côté client, adapté aux véhicules rapides) | Unity Netcode for GameObjects + Relay | <span class="todo">À valider</span> |
| Services backend | Nakama (open source : comptes, amis, groupes/clubs, chat, classements, tournois, portefeuille virtuel, matchmaking) | Firebase, Supabase, PlayFab | <span class="todo">À valider</span> |
| Hébergement backend | Un VPS (Linux, Docker) pour commencer, puis un serveur plus gros ou le cloud | Heroic Cloud (Nakama hébergé) | <span class="todo">À valider</span> |
| Base de données | PostgreSQL ou CockroachDB (fournie avec Nakama) | — | <span class="todo">À valider</span> |
| Vocal | Vivox (Unity) ou Photon Voice | — | <span class="later">Plus tard</span> |
| Wi-Fi local | Mode « hôte local » de la couche réseau, avec découverte sur le réseau local | — | <span class="later">Plus tard</span> |
| Paiements Android | Google Play Billing | Programmes de facturation alternative selon le pays (à vérifier) | <span class="todo">À valider</span> |
| Paiements PC / web | NelsiusPay (Mobile Money, cartes) | Autres agrégateurs | <span class="todo">À valider</span> |
| Analytique | Unity Analytics ou GameAnalytics | Firebase Analytics | <span class="todo">À valider</span> |
| Rapports de plantage | Unity Cloud Diagnostics ou Sentry | Firebase Crashlytics | <span class="todo">À valider</span> |
| Publicités | Unity LevelPlay ou Google AdMob (publicités récompensées uniquement) | — | <span class="todo">À valider</span> |
| Code source | Git + GitHub, Git LFS pour les gros fichiers (modèles 3D, textures, sons) | GitLab | <span class="ok">Validé</span> |

> **Note pour les agents :** les prix, les quotas gratuits et les conditions de ces services changent souvent. Vérifiez-les sur leurs sites officiels avant de figer un choix, et notez la date de vérification ici.

## 6.2 Organisation du projet Unity

```
Assets/
  _AfroRush/
    Art/            (Cars, Tracks, VFX, UI, Materials)
    Audio/          (Music, SFX, Ambience)
    Data/           (ScriptableObjects : voitures, bonus, circuits, économie)
    Prefabs/
    Scenes/         (Boot, Menu, Garage, Track_Douala, Track_Tokyo, Track_Savanna)
    Scripts/
      Core/         (démarrage, services, événements, sauvegarde)
      Vehicle/      (physique, contrôles, dégâts, nitro, drift)
      Race/         (tours, checkpoints, classement, chrono, départ)
      PowerUps/     (boîtes, inventaire, chaque bonus)
      AI/           (pilotes IA, trajectoires, difficulté)
      Network/      (synchronisation, salons, matchmaking)
      Backend/      (comptes, profil, économie, classements)
      UI/           (écrans, HUD, navigation)
      Social/       (amis, stickers, salons privés)
    Tests/          (EditMode, PlayMode)
  ThirdParty/       (packs achetés, jamais modifiés directement)
docs/               (ce document en Markdown + PDF, LICENCES.md)
```

## 6.3 Conventions de code

- **Nommage :** `PascalCase` pour les classes, méthodes et propriétés ; `_camelCase` pour les champs privés ; un fichier par classe.
- **Espaces de noms :** `AfroRush.Vehicle`, `AfroRush.Race`, etc.
- **Données séparées du code :** toute valeur d'équilibrage dans un ScriptableObject ou dans une configuration du serveur, jamais en dur.
- **Découplage :** les systèmes communiquent par événements (par exemple `RaceEvents.OnLapCompleted`), pas par références directes partout.
- **Le serveur décide :** tout ce qui touche à la progression, à l'argent et aux classements est validé côté serveur. Le client n'est jamais cru sur parole.
- **Tests :** chaque système critique (économie, classement, bonus) a des tests automatiques.
- **Git :** une branche par fonctionnalité (`feature/powerup-mine`), une pull request relue par un humain ou un autre agent, et des messages de commit clairs.

## 6.4 Multijoueur

- **Jusqu'à 8 joueurs** par course en ligne. <span class="todo">À valider</span>
- **Modèle :** serveur ou hôte qui fait autorité, avec prédiction et interpolation côté client pour des voitures fluides.
- **Événements validés côté serveur :** ramassage de bonus, impacts, passages aux checkpoints, arrivée.
- **Matchmaking :** par niveau (MMR) et par région (Afrique de l'Ouest et du Centre, Europe, etc.) pour limiter la latence. Objectif : moins de 150 ms de ping.
- **Déconnexion :** l'IA reprend la voiture ; le joueur peut revenir dans les 30 secondes.
- **Écran partagé :** jusqu'à 4 caméras locales et plusieurs manettes, sans réseau.

## 6.5 Données côté serveur (modèle simplifié)

- **Joueur :** identifiant, pseudo, avatar, pays, niveau, XP, ligue, MMR, date de création, paramètres de confidentialité.
- **Portefeuille virtuel :** pièces, diamants, avec un historique de chaque transaction.
- **Garage :** voitures possédées, niveaux d'amélioration, skins équipés.
- **Courses :** résultats, temps, replays fantômes des meilleurs temps.
- **Social :** amis, blocages, signalements, clubs.
- **Circuits créés :** données de l'éditeur, auteur, code, notes, statut de modération.
- **Portefeuille réel (web, plus tard) :** **base séparée**, avec chiffrement, vérification d'identité et journal d'audit.

## 6.6 Sécurité et anti-triche

- Validation côté serveur des temps, des positions et des vitesses impossibles.
- Contrôle des checkpoints : impossible de finir un tour sans tous les passer, dans l'ordre.
- Analyse des replays suspects ; signalement automatique ou par les joueurs.
- Achats vérifiés côté serveur (reçus Google Play, confirmations NelsiusPay).
- Limites de fréquence sur les API, protection contre les comptes en masse.
- Détection des ententes dans les mises (mêmes adversaires, résultats alternés).
- Sanctions graduées : avertissement, suspension, bannissement.

## 6.7 Objectifs de performance

| Plateforme | Matériel visé (minimum) | Objectif |
|---|---|---|
| Android bas de gamme | 3 Go de RAM, puce de milieu de gamme de 2020 | 30 images/s en graphismes bas |
| Android milieu de gamme | 4 à 6 Go de RAM | 60 images/s en graphismes moyens |
| PC minimum | 8 Go de RAM, carte graphique intégrée récente ou GTX 1050 | 60 images/s en 1080p, graphismes bas |
| PC recommandé | 16 Go de RAM, RTX 3060 | 60 images/s et plus en élevé |

Ces objectifs sont <span class="todo">À valider</span> par des tests sur de vrais appareils.

# 7. Spécifications par fonctionnalité

Chaque fonctionnalité a une **fiche** au format ci-dessous. Les agents codent à partir de ces fiches. Voici le modèle, puis les fiches de la V1 en résumé.

## 7.1 Modèle de fiche

> - **Nom :** …
> - **Objectif joueur :** ce que le joueur doit ressentir ou pouvoir faire.
> - **Règles :** liste précise, avec les valeurs (renvoi à la section 3).
> - **Cas particuliers :** déconnexion, égalité, joueur détruit, etc.
> - **Dépendances :** autres systèmes nécessaires.
> - **Critères d'acceptation :** la fonctionnalité est terminée quand…
> - **Tests :** automatiques et manuels.

## 7.2 Fiches de la V1 (résumé)

**F1 – Contrôle du véhicule**
- **Terminé quand :** la voiture accélère, freine, tourne, drifte et utilise la nitro au clavier, à la manette et au tactile ; les 5 statistiques modifient réellement la conduite ; 30 images/s sont tenues sur l'Android de référence.

**F2 – Course et classement**
- **Terminé quand :** le départ se fait avec un compte à rebours ; les tours et les checkpoints sont validés dans l'ordre ; le classement en direct est exact ; l'écran de résultats s'affiche ; une égalité est départagée au millième.

**F3 – Bonus**
- **Terminé quand :** les 5 bonus de la V1 fonctionnent avec les valeurs de la section 3 ; l'inventaire tient 3 bonus ; chaque bonus a son effet visuel et sonore ; les réglages se modifient sans recompiler.

**F4 – IA des adversaires**
- **Terminé quand :** 7 IA finissent une course sans rester bloquées ; elles utilisent les bonus ; les 3 niveaux de difficulté donnent des résultats différents et mesurables.

**F5 – Garage et progression**
- **Terminé quand :** l'XP, les pièces et les niveaux sont calculés selon la section 3 et enregistrés côté serveur ; l'achat et l'amélioration fonctionnent ; tout est synchronisé entre Android et PC.

**F6 – Comptes et sauvegarde**
- **Terminé quand :** connexion invité, e-mail et Google ; liaison d'un compte invité à un vrai compte sans perte ; la progression hors ligne se synchronise sans doublon.

**F7 – En ligne rapide et salons privés**
- **Terminé quand :** 8 joueurs courent ensemble sur Android et PC ; un salon privé se crée avec un code de 6 caractères ; les règles de l'hôte s'appliquent ; une déconnexion est gérée.

**F8 – Écran partagé (PC)**
- **Terminé quand :** 2 joueurs (puis 4) courent sur un même écran avec 2 manettes, à 60 images/s sur le PC recommandé.

**F9 – Boutique et paiements**
- **Terminé quand :** les packs de diamants sont achetables via Google Play Billing (en test) ; les achats sont validés côté serveur ; les skins s'équipent ; les publicités récompensées donnent bien la récompense.

**F10 – Stickers et messages rapides**
- **Terminé quand :** une roue de 8 stickers est utilisable en course ; les autres joueurs les voient ; on peut couper un joueur.

**F11 – Profil et amis**
- **Terminé quand :** profil avec statistiques ; ajout et suppression d'amis ; invitation dans un salon ; blocage et signalement.

**F12 – Tutoriel et accueil**
- **Terminé quand :** un nouveau joueur termine le tutoriel en moins de 3 minutes et arrive à l'accueil avec sa première voiture.

# 8. Backlog et feuille de route

## 8.1 Les phases

| Phase | Contenu principal | Condition pour passer à la suite |
|---|---|---|
| **0. Préparation** | Ce document, outils installés, dépôt Git, choix des services, packs d'assets de départ | Tout est prêt pour coder |
| **1. Prototype « fun »** | Une voiture, un circuit gris (sans décor), drift, nitro, 2 bonus, 3 IA | La course est amusante, testée par 5 personnes |
| **2. Vertical slice** | Douala finalisé, 3 voitures, 5 bonus, HUD, résultats, son | Une course représente la qualité finale |
| **3. Alpha** | 3 circuits, 8 voitures, progression, comptes, garage, boutique de test | Tout le contenu de la V1 est présent |
| **4. Bêta en ligne** | En ligne, salons privés, écran partagé, amis, stickers, anti-triche de base | Stable avec 50 à 200 testeurs |
| **5. Lancement (soft launch)** | Sortie Android au Cameroun et dans 1 ou 2 pays, et PC | Rétention et plantages acceptables (section 13) |
| **6. Lancement global** | Plus de pays, marketing complet | — |
| **7. Après le lancement** | Saisons, tournois, vocal, Wi-Fi local, éditeur de pistes, clubs, web, iPhone, argent réel web (si autorisé) | — |

Les durées dépendent du temps disponible et du matériel. On les estimera après la phase 1, quand le rythme réel sera connu.

## 8.2 Backlog de la phase 0 et de la phase 1 (exemple de format)

- [ ] Créer le dépôt GitHub avec Git LFS et le `.gitignore` pour Unity
- [ ] Installer Unity 6 LTS (URP) et créer le projet avec l'organisation de la section 6.2
- [ ] Ajouter ce document dans `docs/`
- [ ] Choisir un pack de voiture de base et un pack de circuit de test
- [ ] F1 : contrôleur de véhicule (accélération, freinage, direction)
- [ ] F1 : drift et jauge de nitro
- [ ] F2 : checkpoints, tours, chrono
- [ ] F3 : boîtes de bonus, inventaire, Éclair et Bouclier
- [ ] F4 : 3 IA qui suivent une trajectoire
- [ ] Build Android de test et mesure des images/s
- [ ] Session de test avec 5 personnes, et notes sur le « fun »

## 8.3 Définition de « terminé » (pour toute tâche)

1. Le code compile sans avertissement important.
2. Les critères d'acceptation de la fiche sont remplis.
3. Les tests automatiques passent.
4. La fonctionnalité a été testée sur Android et sur PC.
5. Le document est mis à jour si une règle ou une valeur a changé.

# 9. Guide des agents IA

## 9.1 Les rôles

| Agent | Responsabilités | Sections de référence |
|---|---|---|
| **Directeur de projet** (toi, aidé d'un agent) | Priorités, validation des propositions, cohérence d'ensemble | Toutes |
| **Agent game design** | Règles, équilibrage, progression, propositions d'amélioration | 2, 3, 11 |
| **Agent gameplay (Unity/C#)** | Véhicule, course, bonus, IA, écran partagé | 2, 6, 7 |
| **Agent réseau et backend** | Multijoueur, serveur, base de données, sécurité, anti-triche | 6, 7, 12 |
| **Agent UI/UX** | Écrans, HUD, navigation, accessibilité | 4, 5 |
| **Agent art et assets** | Recherche de packs, prompts d'images, intégration, licences | 4, 12 |
| **Agent QA (tests)** | Plans de test, tests automatiques, rapports de bugs | 7, 10 |
| **Agent marketing et communauté** | Contenus, fiche store, réseaux sociaux, influenceurs | 13, 15 |
| **Agent juridique et business** (en appui, jamais à la place d'un juriste) | Checklists, brouillons de CGU, budget | 12, 14 |

## 9.2 Prompt de départ commun (à copier en début de session)

> Tu travailles sur **Afro Rush**, un jeu de course arcade réaliste avec bonus de combat (Unity 6, URP, C#), d'abord pour Android et PC. Le document de référence est `docs/afro-rush-gdd.md`. Avant d'agir, lis la section concernant ta tâche. Respecte les points marqués « Validé ». Pour tout point « À valider » ou toute amélioration, propose avec le format de proposition du document. Ne mets jamais de valeurs d'équilibrage en dur dans le code. Après un changement accepté, mets à jour le document et son journal des modifications.

## 9.3 Façon de travailler

1. **Une tâche à la fois**, tirée du backlog (section 8).
2. L'agent **annonce son plan** en quelques lignes, puis il code.
3. Il **teste** (tests automatiques et vérification dans Unity).
4. Il **ouvre une pull request** avec un résumé, des captures et les tests effectués.
5. **Relecture** par toi ou par un autre agent, fusion, puis mise à jour du backlog.
6. Une fois par semaine, un **point de cohérence** : document, backlog et état réel du jeu.

## 9.4 Limites à connaître

- Les agents peuvent se tromper : **toujours tester** ce qu'ils produisent.
- Ils n'ont pas accès aux comptes (Google Play, serveurs, paiements) sans ton action. **Ne partage jamais de mots de passe ni de clés secrètes dans une conversation.** Utilise des variables d'environnement et des fichiers de secrets ignorés par Git.
- Pour les questions juridiques et l'argent réel, un agent aide à préparer, mais **un professionnel valide**.

# 10. Tests et qualité

- **Tests automatiques :** calculs d'économie, d'XP, de classement et de règles des bonus (Unity Test Framework).
- **Tests de jeu :** une session de test à chaque fin de phase, avec un formulaire court (fun, difficulté, bugs, envie de rejouer).
- **Appareils de test :** au moins 1 Android bas de gamme (3 Go de RAM), 1 Android milieu de gamme et 1 PC modeste. <span class="todo">À valider</span>
- **Performance :** images/s, temps de chargement (moins de 15 s sur l'Android de référence), mémoire, taille de l'application, consommation de données par course en ligne.
- **Réseau :** tests avec latence élevée et pertes de paquets (simulation de 3G ou 4G faible).
- **Bêta :** test fermé sur Google Play avec 50 à 200 joueurs, puis test ouvert.
- **Suivi des bugs :** GitHub Issues, avec étiquettes (critique, majeur, mineur) et étapes pour reproduire.


# 11. Monétisation et événements

## 11.1 Principes <span class="ok">Validé</span>

- **Pas de « payer pour gagner ».** L'argent achète l'apparence, le confort et du temps, jamais un avantage décisif en compétition.
- **Des prix justes**, adaptés au pouvoir d'achat de chaque pays.
- **Les publicités sont toujours au choix du joueur**, jamais imposées en pleine partie.

## 11.2 Sources de revenus

| Source | Détail | Version |
|---|---|---|
| Skins et personnalisation | Peintures, motifs wax et kente, jantes, néons, traînées de nitro, klaxons | V1 |
| Voitures | Achetables en pièces (en jouant) ; certaines voitures cosmétiques en diamants, équilibrées dans leur classe | V1 |
| Packs de diamants | 200, 500, 1 000 FCFA et plus | V1 |
| Publicités récompensées | Doubler les gains d'une course, roue quotidienne, pièces bonus (plafonné par jour) | V1 |
| Pass de saison | Piste gratuite et piste premium, environ 1 000 FCFA | Plus tard |
| Offre de départ | Pack à prix réduit, une seule fois, pour les nouveaux joueurs | V1 |
| Abonnement « VIP » | Bonus d'XP, pas de publicités, skin mensuel | Plus tard, <span class="todo">À valider</span> |
| Sponsoring | Marques locales sur des circuits, tournois sponsorisés | Plus tard |
| Argent réel sur le web | Commission sur les défis (seulement si licence obtenue) | Plus tard, sous conditions |

## 11.3 Événements et live ops <span class="later">Plus tard</span>

- **Défis quotidiens et hebdomadaires :** par exemple « 3 drifts de 5 s », « gagner avec une classe C ».
- **Événements à thème :** CAN et Coupe du monde (couleurs nationales, sans logos officiels), fêtes de fin d'année, Ramadan, fêtes nationales.
- **Week-ends double XP.**
- **Nouveau contenu à chaque saison :** un circuit, 2 voitures et des skins à thème.

# 12. Légal et conformité

> Cette section est une **checklist de préparation**. Elle ne remplace pas l'avis d'un juriste.

## 12.1 À faire avant la sortie

- [ ] **Vérifier le nom « Afro Rush »** sur Google Play, Steam et les registres de marques (OAPI pour l'Afrique francophone, puis d'autres si besoin), et réserver le nom de domaine et les réseaux sociaux.
- [ ] **Structure légale :** créer une entreprise pour encaisser les revenus et signer les contrats (sinon, utiliser le statut existant de Nelsius Studio si adapté).
- [ ] **CGU (conditions d'utilisation)** et **politique de confidentialité**, accessibles dans le jeu et sur le site.
- [ ] **Âge minimum** et classification (questionnaire IARC sur Google Play) ; contrôle parental pour les fonctions sociales.
- [ ] **Données personnelles :** collecter le minimum, permettre de supprimer son compte, respecter les lois des pays visés (y compris le RGPD si des joueurs européens jouent).
- [ ] **Règles de Google Play :** facturation, publicités, contenus générés par les joueurs (modération obligatoire), jeux d'argent.
- [ ] **Licences :** un fichier `LICENCES.md` qui liste chaque asset, sa source, sa licence et sa preuve d'achat.
- [ ] **Musique :** un contrat écrit avec chaque artiste (utilisation dans le jeu, dans le trailer, en streaming, durée, territoire, rémunération).
- [ ] **Marques et lieux :** voitures fictives, aucun logo réel, lieux inspirés (pas de bâtiments sous marque déposée).

## 12.2 Modération et protection des joueurs

- Filtre d'insultes sur les pseudos, le chat, les noms de circuits et les noms de clubs.
- Couper, bloquer et signaler en un clic, avec une équipe ou un outil de traitement des signalements.
- Vocal coupé par défaut avec les inconnus, et restreint pour les mineurs.
- Les circuits et contenus créés par les joueurs peuvent être signalés et retirés.

## 12.3 Argent réel sur le web <span class="later">Plus tard, sous conditions</span>

À n'activer qu'une fois **toutes** ces conditions réunies :
1. Avis juridique écrit sur la qualification (jeu d'adresse ou jeu d'argent) dans chaque pays visé.
2. Licence ou autorisation des autorités compétentes.
3. Vérification d'identité et de l'âge (18 ans et plus), et mesures anti-blanchiment.
4. Accord des partenaires de paiement (opérateurs Mobile Money, cartes, agrégateur).
5. Outils de jeu responsable : limites de dépôt, auto-exclusion, historique.
6. Aucun lien ni aucune promotion depuis les applications mobiles.

# 13. Marketing et lancement

## 13.1 Positionnement

**« Le premier jeu de course de combat qui roule dans les rues d'Afrique, et du monde. »** <span class="todo">À valider</span>

## 13.2 Avant le lancement (dès le prototype)

- **Construire en public :** sur TikTok, Instagram et YouTube Shorts, montrer les coulisses (premier drift, Douala en 3D, sondages sur les voitures).
- **Communauté :** une chaîne WhatsApp, un serveur Discord et une page Facebook ; recruter des bêta-testeurs.
- **Page de pré-inscription** sur Google Play, et liste d'e-mails sur le site.
- **Artistes partenaires :** annoncer les titres de la bande-son avec eux (chacun touche son public).
- **Créateurs de contenu :** donner un accès anticipé à des créateurs gaming et lifestyle africains.

## 13.3 Le lancement

- **Soft launch :** Android au Cameroun et dans 1 ou 2 pays voisins, plus le PC (Steam ou itch.io, et le site). On mesure, on corrige, puis on élargit.
- **Fiche Play Store (ASO) :** titre avec mots-clés (« course », « voiture », « multijoueur »), vidéo de 30 s, 6 à 8 captures fortes, description en français et en anglais.
- **Trailer :** 60 à 90 s, montrant Douala de nuit, des bonus spectaculaires, la musique et le multijoueur.
- **Événement de lancement :** un tournoi en ligne avec des lots sponsorisés, et un tournoi physique dans un cybercafé ou une université.
- **Programme de parrainage :** un ami invité rapporte des récompenses aux deux joueurs.

## 13.4 Indicateurs à suivre (repères indicatifs)

| Indicateur | Repère pour un jeu mobile sain | Rôle |
|---|---|---|
| Rétention J1 / J7 / J30 | Environ 35 % / 15 % / 5 % | Le jeu donne-t-il envie de revenir ? |
| Durée par session | 10 à 20 minutes | Engagement |
| Taux de plantage | Moins de 1 % des sessions | Qualité |
| Taux de payeurs | 1 à 3 % des joueurs actifs | Monétisation |
| Coût d'acquisition et revenu par joueur | Revenu par joueur supérieur au coût d'acquisition | Rentabilité de la publicité payante |

Ces repères sont des ordres de grandeur courants dans l'industrie, à affiner avec nos propres données.

# 14. Business plan et budget

## 14.1 Coûts de départ (estimation à compléter)

| Poste | Estimation | Notes |
|---|---|---|
| Unity Personal | Gratuit | Sous le seuil de revenus de Unity |
| Compte développeur Google Play | Frais unique d'environ 25 $ | À vérifier sur le site de Google |
| Steam (si PC sur Steam) | Frais par jeu d'environ 100 $ | À vérifier |
| Packs d'assets | 0 à 300 $ au départ | Commencer avec des packs gratuits |
| Serveur backend (VPS) | Quelques dizaines de dollars par mois au départ | Augmente avec le nombre de joueurs |
| Nom de domaine et site | Déjà disponible (Nelsius Studio) | — |
| Juriste (CGU, contrats, marque) | À chiffrer localement | Indispensable avant l'argent réel |
| Marketing de lancement | Petit budget, surtout de l'organique | Publicités payantes plus tard |
| Matériel (laptop RTX) | Environ 600 000 FCFA en occasion | Voir les recherches précédentes |

Tous les montants sont <span class="todo">À valider</span> et doivent être vérifiés au moment de dépenser.

## 14.2 Financement possible

- Revenus des activités actuelles (création de sites, NelsiusPay).
- Concours et programmes pour startups et jeux vidéo en Afrique, incubateurs.
- Sponsors locaux (télécoms, boissons, marques de mode).
- Précommandes ou packs « fondateur » sur PC.

## 14.3 Objectifs de la première année <span class="todo">À valider</span>

- Sortir le soft launch Android et PC.
- Atteindre une première communauté de 10 000 joueurs.
- Couvrir les frais de serveurs grâce aux revenus du jeu.

# 15. Support et communauté après le lancement

- **Support :** FAQ dans le jeu, formulaire de contact, réponses sous 48 h, WhatsApp Business pour les questions de paiement.
- **Communauté :** Discord (annonces, signalements de bugs, suggestions, tournois), concours de captures et de circuits.
- **Mises à jour :** un correctif rapide si un bug est critique, du contenu chaque mois, une saison toutes les 6 à 8 semaines.
- **Écoute des joueurs :** un vote mensuel sur la prochaine voiture ou la prochaine ville.
- **Ambassadeurs :** des joueurs actifs et créateurs, avec un badge et des récompenses.

# Annexe A – Journal des modifications

| Date | Version | Changement | Auteur |
|---|---|---|---|
| 10/11/2026 | 0.1 | Création du document à partir des décisions de la discussion | Nelson + Claude |

# Annexe B – Questions ouvertes

- [ ] Le nom « Afro Rush » est-il libre (stores, marques, domaine) ?
- [ ] Photon Fusion ou Netcode for GameObjects ? Nakama ou un autre backend ?
- [ ] Quels pays pour le soft launch, en plus du Cameroun ?
- [ ] Quels artistes pour la bande-son, et à quelles conditions ?
- [ ] Le nom de la monnaie premium (diamants ou autre) ?
- [ ] Quelles villes après les 3 de la V1, et dans quel ordre ?
- [ ] Quelles options de paiement alternatif Google autorise-t-il au Cameroun ?

# Annexe C – Glossaire

| Terme | Définition |
|---|---|
| **URP / HDRP** | Les deux modes de rendu de Unity : URP pour le multiplateforme, HDRP pour un rendu très réaliste sur PC et consoles |
| **GDD** | Game Design Document : la description du jeu et de ses règles |
| **V1** | La première version publiée (Android et PC) |
| **Vertical slice** | Une petite partie du jeu finie au niveau de qualité final |
| **Soft launch** | Une sortie limitée à quelques pays, pour tester avant la sortie mondiale |
| **MMR / Elo** | Une note de niveau qui sert à créer des matchs équilibrés |
| **Fantôme** | L'enregistrement de la course d'un joueur, contre lequel on peut courir |
| **Live ops** | Les événements et le contenu ajoutés régulièrement après la sortie |
| **KYC** | La vérification d'identité des utilisateurs |
| **ScriptableObject** | Un fichier de données Unity qui permet de régler le jeu sans toucher au code |
| **Pull request** | Une proposition de modification du code, relue avant d'être intégrée |
| **Cross-play** | Des joueurs de plateformes différentes qui jouent ensemble |
