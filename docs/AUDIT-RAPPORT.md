# Rapport final de l'audit — HabitFlow 1.8.1

Audit et refactorisation réalisés le 3 décembre 2026, à partir de la
version 1.8.0 (build 9, commit `39441f2`). Le diagnostic de départ et le plan
sont dans `docs/AUDIT.md` ; ce rapport décrit ce qui a été fait, ce qui a été
vérifié, et ce qui ne l'a pas été.

Commits de l'audit : `104ea29`, `649593b`, `af9755d`, puis ce rapport.
Bilan : 70 fichiers modifiés (+1 789 / −678 lignes), dont environ 450 lignes
de pur reformatage.

## A. État initial

HabitFlow est une app iOS en Swift 6 (concurrence stricte), SwiftUI et
SwiftData, avec widgets, Live Activities, contrôles iOS 18, App Intents,
notifications locales et lecture Santé. Elle n'a aucune dépendance externe
et compte environ 19 600 lignes. Elle est compilée par Codemagic et installée
avec SideStore.

| ID | Priorité | Problème | Statut final |
| --- | --- | --- | --- |
| C1 | Critique | Base illisible : repli silencieux sur un stockage vide en mémoire, qui pouvait écraser sauvegardes, widget et rappels | **Corrigé** |
| C2 | Critique | Versions 1.6 à 1.8 jamais compilées pour iOS | **Corrigé** : build #8 vert (compilation Release + 21 tests iOS) |
| C3 | Critique | Entitlements absents de l'IPA (groupe d'apps du widget, Santé) | **Confirmé sur l'IPA, corrigé côté CI, à vérifier sur l'iPhone** |
| E1 | Élevée | Calculs lourds sur le fil principal | **Corrigé** : 2,1 à 3,5 fois plus rapides, badges hors fil principal |
| E2 | Élevée | Replanification des rappels non sérialisée | **Corrigé** |
| E3 | Élevée | Instantanés reconstruits en boucle | **Corrigé** sur les chemins identifiés |
| M1 | Moyenne | Vues très longues | **Non traité** (justification en F) |
| M2 | Moyenne | `Habit.swift` et `HabitService.swift` volumineux | **Non retenu** (justification en F) |
| M3 | Moyenne | Règles de mode dispersées, défaut du widget | **Corrigé** |
| M4 | Moyenne | Code mort, dossier externe impossible à retirer | **Corrigé** |
| M5 | Moyenne | Numéro de version écrit en dur | **Corrigé** |
| M6 | Moyenne | Ni format ni lint | **Corrigé** |
| M7 | Moyenne | Tests manquants | **Corrigé** (8 tests ajoutés) |
| M8 | Moyenne | Schéma SwiftData non versionné | **Non retenu** (justification en F) |
| F1 | Faible | Formatage hétérogène | **Corrigé** |
| F2 | Faible | README qui dérive | **Corrigé** (état, tests, IPA, arborescence) |
| F3 | Faible | Déballages forcés de littéraux | Inchangé : sûrs, hors du code exécuté par l'utilisateur |

Problèmes découverts pendant l'implémentation et corrigés :

- **Sauvegarde automatique** : les échecs étaient ignorés sans trace (le seul
  avertissement de compilation du build #8). L'échec de la copie hors de
  l'app, ou un dossier choisi devenu inaccessible, passaient inaperçus dès
  que la copie locale réussissait.
- **Enchaînements** : supprimer l'habitude suivante laissait une référence
  orpheline, et le sélecteur « Ensuite » se retrouvait sans option
  correspondante.
- **Fiche d'une habitude** : la heatmap reconstruisait l'instantané complet
  pour chaque case (jusqu'à 90). Les statistiques étaient recalculées 4 fois
  par rendu et l'historique regroupé 3 fois.

## B. Modifications réalisées

### Fichiers créés

| Fichier | Rôle |
| --- | --- |
| `docs/AUDIT.md`, `docs/AUDIT-RAPPORT.md` | Audit de départ et ce rapport |
| `.swift-format` | Règles de format, proches du style existant |
| `scripts/check.sh` | Vérifications locales : format strict, syntaxe de chaque fichier, tests du domaine |
| `Sources/Utilities/AppInfo.swift` | Version lue uniquement dans Info.plist |
| `Tests/DomainTests/FastPathEquivalenceTests.swift` | Équivalence des calculs accélérés avec le calcul direct |
| `Tests/HabitFlowTests/BackupAndWidgetTests.swift` | Sauvegarde 1.6 à 1.8, affichage immédiat du widget |

### Fichiers et code supprimés

Aucun fichier supprimé. Neuf fonctions sans aucun appelant ont été retirées,
après vérification dans `Sources`, `Shared`, `Widget` et `Tests` :

- `AppFormatters.greeting` et `weekdayLong` ;
- `AppRouter.showHabits` ;
- `SchedulingEngine.cappedCompletions`, `completionDays(inWeekContaining:)`
  et `completionCount(inWeekContaining:habit:)` ;
- `HabitVacation.intersects` ;
- `StatisticsView.chartLegend` ;
- `HabitDetailView.pluralized`.

`SchedulingEngine.isExpectedDay` est devenue privée, n'ayant plus d'appelant
externe après l'optimisation.

### Modifications par module

**Stockage de secours (C1)**
- `ModelContainerFactory` renvoie le conteneur avec l'erreur éventuelle ;
  `AppEnvironment` expose `isUsingFallbackStore`.
- `RootView` regroupe le lancement et le retour au premier plan dans
  `refreshOnForeground()`, au lieu de deux copies du même code.
- En mode secours, `RootView` ne fait plus aucun effet de bord : widget, Live
  Activities, badges, alerte de série, rappels et sauvegarde automatique.
  Un bandeau prévient l'utilisateur.
- `AutoBackupService` n'écrit aucune sauvegarde et `SettingsView` refuse la
  restauration, pour ne rien écraser.

**Domaine (E1)**
- `HabitSnapshot` garde les jours de validation triés et leurs sommes
  cumulées : compter les validations d'une période passe d'un parcours de
  tout l'historique à deux recherches dichotomiques.
- Les variantes `normalizedDay` (`isDue`, `isCompleted`, `completionCount`,
  `isExcluded`) évitent de renormaliser une date déjà ramenée au début du
  jour. `Calendar.startOfDay` coûte environ 6 µs et était appelé des
  centaines de milliers de fois.
- `expectedDays` renvoie toujours des débuts de journée, y compris dans les
  fuseaux où minuit est sauté lors d'un changement d'heure.
- `HabitCompletionMode` gagne quatre propriétés (`isAutoValidated`,
  `tracksQuantity`, `hasSingleDailyValidation`, `forcesDailyFrequency`)
  utilisées par l'éditeur, le service et `RootView` (M3).

**Services**
- `AchievementCenter` calcule les badges hors du fil principal, sur des
  instantanés `Sendable`. Seul le dernier calcul est appliqué ; une remise à
  zéro invalide les calculs en cours.
- `NotificationService` exécute les passes de programmation l'une après
  l'autre, via une file d'attente sur le MainActor (E2).
- `AutoBackupService` mémorise et expose le dernier échec, total ou partiel.
  Il signale un dossier externe devenu inaccessible et efface l'échec quand
  le dossier est retiré.
- `HabitService.delete` arrête les enchaînements qui menaient à l'habitude
  supprimée.
- `WidgetUpdater` lit les séries via `globalStreaks`. Il construit les
  instantanés une seule fois pour les 7 jours du widget « Semaine ».
- `BackupService` lit la version via `AppInfo`.

**Vues**
- Tableau de bord : habitudes du jour calculées une seule fois par rendu ;
  la série seule remplace les statistiques agrégées.
- Progrès : constats calculés au rafraîchissement par
  `StatisticsViewModel`, et non plus à chaque rendu.
- Fiche d'une habitude : instantané unique pour la heatmap ; statistiques et
  historique calculés une fois par rendu.
- Réglages :
  - bouton « Ne plus copier dans ce dossier » ;
  - motif du dernier échec de sauvegarde ;
  - version via `AppInfo` ;
  - restauration refusée en mode secours.
- Éditeur :
  - le sélecteur « Ensuite » garde l'habitude choisie même en pause ;
  - les conditions de mode passent par les nouvelles propriétés.
- Résumé mensuel : série via `globalStreaks`.

**Code partagé (app et widget)**
- `WidgetHabitEntry.toggled()` suit l'action réelle de l'appui. Une habitude
  « à arrêter » est validée et jamais décochée, alors qu'elle était inversée
  visuellement.
- `HabitFlowShared.appGroupIdentifier` lit le groupe réellement accordé par
  SideStore (clé `ALTAppGroups`), puis le nom déclaré à défaut.

**CI (`codemagic.yaml`)**
- Étape « Vérifier le format (informatif) » : affiche les écarts sans arrêter
  le build. Codemagic est le seul moyen de produire l'IPA, et une version de
  swift-format différente ne doit pas bloquer l'installation.
- Étape « IPA SideStore » : copie l'app compilée et la signe « ad hoc » avec
  les entitlements de `Config/`. `HabitFlow-unsigned.ipa` reste produit à
  l'identique, et un échec de cette étape n'arrête pas le build. Le script a
  été testé localement dans les deux cas, réussite et échec de `codesign`.

**Formatage (M6, F1)**
- 47 fichiers reformatés par `swift format`, imports triés.
- Les fichiers avant et après ont été comparés sans aucun espace : ils sont
  identiques, donc le reformatage ne touche que les espaces et les retours à
  la ligne. Aucune chaîne multiligne n'est concernée.

**Documentation**
- README : état de validation, vérifications locales, deux IPA, arborescence
  régénérée depuis les vrais fichiers, version 1.8.1 (build 10).

## C. Sécurité

| Point | Constat et action |
| --- | --- |
| Secrets | Aucun secret dans le dépôt : recherche refaite sur l'état final (jetons, clés privées, mots de passe). Le jeton Codemagic est lu au moment de l'appel depuis `~/.config/codemagic/token`, jamais affiché ni écrit dans le dépôt. |
| Intégrité des données | Le mode secours ne peut plus remplacer une sauvegarde réelle par une sauvegarde vide, ni restaurer dans un stockage temporaire. Les échecs de sauvegarde sont visibles. |
| Entitlements | L'IPA SideStore n'embarque que les droits déjà déclarés dans `Config/` : groupe d'apps et Santé en lecture. Aucune nouvelle permission. La signature « ad hoc » n'est pas un secret ; SideStore la remplace par la sienne. |
| Entrées externes | Inchangé : liens profonds validés, import de sauvegarde strict et annulé en cas d'erreur. La clé `ALTAppGroups` vient d'Info.plist, dans le bundle signé : ce n'est pas une entrée externe. |
| Réseau, dépendances | Aucun appel réseau, aucune dépendance tierce. |
| À connaître | Siri et Raccourcis peuvent valider une habitude sans déverrouillage (comportement par défaut d'iOS). Les sauvegardes du dossier Fichiers contiennent le journal et les humeurs. |

## D. Performances

Mesures du domaine dans les mêmes conditions, même session : Release, Linux,
meilleur de 5 passages, 20 habitudes avec 2 ans d'historique. Le code
d'origine (`39441f2`) et le code final ont été extraits côte à côte.

| Calcul | Avant | Après | Gain |
| --- | ---: | ---: | ---: |
| Statistiques agrégées | 312 ms | 127 ms | ×2,5 |
| Statistiques des 20 habitudes | 311 ms | 123 ms | ×2,5 |
| Activité sur 365 jours | 328 ms | 136 ms | ×2,4 |
| Réussite par jour de la semaine | 313 ms | 132 ms | ×2,4 |
| Badges | 583 ms | 272 ms | ×2,1, et hors fil principal |
| Constats | 62 ms | 18 ms | ×3,5, et une fois par rafraîchissement au lieu de chaque rendu |
| Récap annuel | 463 ms | 206 ms | ×2,2 |
| Séries en danger | 58 ms | 18 ms | ×3,2 |
| Série globale | 3,1 ms | 3,2 ms | inchangé |

Effets sur l'app :

- **Tableau de bord et widget** : ils calculaient les statistiques agrégées
  (312 ms) pour n'en afficher que la série. Ils utilisent désormais la série
  globale (3 ms), au résultat identique.
- **Après un appui** : le recalcul des badges ne bloque plus l'interface.
- **Fiche d'une habitude** : de jusqu'à 90 reconstructions d'instantané par
  rendu à une seule. Avec 547 jours d'historique, chaque reconstruction
  parcourt les validations et décode cinq blocs JSON. Gain non chiffré :
  aucun profilage iOS n'est possible depuis Linux.

Coût introduit : construire un instantané passe de 46 à 103 µs pour 547 jours
d'historique, à cause du tri et des sommes cumulées. C'est négligeable face
au parcours des validations par le modèle (environ 3 ms, dominé par
`startOfDay`) et compensé par les reconstructions supprimées.

Non mesuré : temps réels sur iPhone, mémoire, autonomie. Ils demandent
Instruments sur macOS et un appareil.

## E. Tests

| Vérification | Résultat | Où |
| --- | --- | --- |
| Tests du domaine (XCTest) | 70 réussis, 0 échec (66 existants + 4 nouveaux) | Local, Swift 6.4, Linux |
| Tests du format de sauvegarde (Swift Testing) | 4 réussis | Local |
| Format (`swift format lint --strict`) | 0 écart | Local |
| Syntaxe de chaque fichier Swift | 0 erreur | Local |
| Robustesse des tests d'équivalence | Avec une erreur volontaire dans la recherche dichotomique : 1 720 échecs. Code restauré : 0 échec. | Local |
| Compilation Swift 6 stricte des mécanismes concurrents ajoutés | File des rappels et badges en arrière-plan reproduits avec des types non `Sendable` : compilation sans erreur, ordre d'exécution vérifié | Local |
| Compilation iOS 1.8.0 et 21 tests de persistance | Réussis (build #8). Un seul avertissement, corrigé depuis. | Codemagic |
| Compilation iOS 1.8.1 et 25 tests de persistance | Réussis (build #10, commit `af9755d`), **0 avertissement** du compilateur | Codemagic |
| IPA SideStore | Produit ; `codesign -d` confirme le groupe d'apps (app et widget) et Santé (app) | Codemagic |

Les 8 tests ajoutés :

- **Domaine** :
  - décomptes par période contre la somme directe, sur données aléatoires
    reproductibles ;
  - variantes normalisées contre normalisantes, sur 14 mois avec trois
    changements d'heure ;
  - jours attendus qui restent des débuts de journée ;
  - propriétés de mode.
- **iOS** :
  - aller-retour d'une sauvegarde avec les réglages 1.6 à 1.8 ;
  - affichage immédiat du widget ;
  - suppression de la cible d'un enchaînement ;
  - vacances globales.

Non testé : interface (aucun test UI), accessibilité (VoiceOver, Dynamic
Type), widget et notifications sur l'appareil, installation SideStore.

## F. État final

- Version 1.8.1 (build 10), sur `main`.
- La CI enchaîne :
  1. format (informatif) ;
  2. tests sur simulateur ;
  3. compilation Release ;
  4. IPA non signé ;
  5. IPA SideStore.
- Build #10 (commit `af9755d`) entièrement vert : 25 tests de persistance,
  compilation Release sans avertissement, deux IPA produits. Le journal de
  l'étape de format n'est pas exposé par l'API Codemagic : son contenu n'a
  pas été lu (l'étape ne peut pas échouer).
- Les commits postérieurs (ce rapport, README, déplacement d'un commentaire
  de documentation) ne touchent pas le code compilé.
- Avant chaque commit : `./scripts/check.sh` (environ 20 s).

Points ouverts, par ordre d'importance :

1. **C3, à vérifier sur l'iPhone** :
   - installer `HabitFlow-sidestore.ipa` ;
   - vérifier que le widget affiche les habitudes du jour et que Santé
     propose l'autorisation.
   Si SideStore refuse cet IPA, `HabitFlow-unsigned.ipa` reste disponible,
   identique à avant.
2. **M8, `VersionedSchema` SwiftData** : à introduire seulement à la
   prochaine modification non triviale du schéma, testée sur une copie réelle
   de la base. Un schéma v1 qui ne correspondrait pas exactement à la base
   ferait échouer l'ouverture, donc déclencherait le mode secours.
3. **M1, vues longues** : `HabitDetailView` (≈ 1 380 lignes) et
   `HabitEditorView` (≈ 1 030). Extraire des sous-vues sans compilateur
   SwiftUI local reviendrait à faire un cycle Codemagic par erreur, pour un
   gain purement structurel : non fait. À faire sur un Mac, avec Xcode et
   l'aperçu.
4. **M2, découpage de `Habit.swift` et `HabitService.swift`** : non retenu.
   Leurs fonctions privées servent à plusieurs sections ; les répartir en
   fichiers obligerait à les rendre visibles à tout le module, ce qui
   affaiblirait l'encapsulation. Les sections `MARK` suffisent.

## G. Évaluation finale honnête

**Ce qui est solide**

- Les optimisations du domaine sont prouvées équivalentes :
  - 940 valeurs identiques avant et après ;
  - tests d'équivalence permanents ;
  - test de mutation.
- Elles ont été mesurées dans les mêmes conditions.
- Le reformatage est prouvé sans effet sur le code.
- Le mode secours et la file des rappels suppriment des scénarios réels de
  perte ou d'incohérence de données.
- Les versions 1.6 à 1.8, jamais compilées au début de l'audit, ont passé la
  compilation iOS et les 21 tests de persistance.

**Ce qui reste incertain**

- Tout ce qui touche l'interface n'a été vérifié que par la compilation
  Codemagic et les tests de persistance. Aucun écran n'a été vu.
  - Le bandeau de secours, l'affichage de l'échec de sauvegarde et le bouton
    de dossier sont simples, mais non vus.
- L'IPA SideStore repose sur deux comportements de SideStore que je n'ai pas
  pu tester :
  - lecture des entitlements de la signature « ad hoc » ;
  - clé `ALTAppGroups`.
- L'effet des optimisations sur iPhone n'est pas chiffré.

**Risques résiduels**

- Le surcoût de construction d'un instantané (+57 µs) est réel mais faible.
- La file des rappels suppose que chaque passe se termine. Toutes les
  attentes portent sur des API système qui répondent toujours, mais une
  passe bloquée bloquerait les suivantes.

**Prochaines étapes conseillées**

1. Tester l'IPA SideStore sur l'iPhone (widget, Santé).
2. Profiler le tableau de bord et la fiche avec Instruments, sur un
   historique long.
3. Extraire les sous-vues des deux plus longues vues sur un Mac.
4. Préparer `VersionedSchema` avant la prochaine évolution du modèle.
