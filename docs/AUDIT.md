# Audit technique de HabitFlow

Audit réalisé le 3 décembre 2026 sur la version 1.8.0 (build 9), commit
`39441f2`. Ce document décrit l'état initial, les problèmes classés par
priorité et le plan de refactorisation. L'avancement est suivi dans la
section « Suivi » en fin de document.

> Document de départ, conservé tel quel. Ce qui a été fait, vérifié ou
> écarté est décrit dans `docs/AUDIT-RAPPORT.md`.

## 1. Cartographie

### Technologies

| Domaine | Choix |
| --- | --- |
| Langage | Swift 6, concurrence stricte (`SWIFT_STRICT_CONCURRENCY: complete`) |
| Interface | SwiftUI, iOS 17 minimum, iPhone uniquement, portrait |
| Données | SwiftData (`Habit`, `HabitCompletion`), JSON dans des `Data?` pour les structures |
| Extensions | WidgetKit (4 widgets, 2 Live Activities, 2 contrôles iOS 18) |
| Système | App Intents / Siri, UserNotifications, HealthKit (lecture), ActivityKit |
| Dépendances externes | Aucune (frameworks Apple uniquement) |
| Projet | XcodeGen (`project.yml`), CI Codemagic (`codemagic.yaml`), IPA non signé pour SideStore |
| Tests | XCTest (domaine, Linux et macOS) + Swift Testing (persistance, simulateur iOS) |

Le projet n'utilise ni JavaScript ni TypeScript : ESLint, Prettier et
TypeScript strict ne s'appliquent pas. Les équivalents Swift sont le mode de
concurrence strict de Swift 6 (déjà actif) et `swift-format` (lint et
formatage).

### Arborescence (≈ 19 600 lignes de Swift)

| Dossier | Fichiers | Lignes | Rôle |
| --- | ---: | ---: | --- |
| `Sources/Domain` | 18 | 3 300 | Logique métier pure, sans SwiftUI ni SwiftData. Compilée seule par SwiftPM (`Package.swift`) et testée sous Linux. |
| `Sources/Models` | 3 | 1 050 | Modèles SwiftData et accès typés au JSON stocké. |
| `Sources/Services` | 10 | 2 500 | Écriture des données (`HabitService`), notifications, widgets, Live Activities, Santé, sauvegardes. |
| `Sources/Views` | 19 | 7 700 | Écrans SwiftUI et deux modèles de vue `@Observable`. |
| `Sources/Components`, `Utilities` | 6 | 990 | Composants réutilisables, formatage, design. |
| `Sources/App` | 8 | 830 | Point d'entrée, routage, App Intents, actions de notification et de widget. |
| `Shared` | 6 | 400 | Code compilé dans l'app **et** l'extension (instantané du widget, intents interactifs). |
| `Widget` | 8 | 1 050 | Extension WidgetKit. |
| `Tests` | 6 | 1 800 | 66 tests XCTest du domaine + 21 tests Swift Testing de persistance. |

### Flux principaux

1. **Écriture** : vue → `HabitService` (MainActor) → `ModelContext.save()`.
2. **Effets de bord** : `RootView` observe un jeton dérivé de toutes les
   habitudes et, à chaque changement, met à jour l'instantané du widget, les
   Live Activities, les badges et l'alerte « série en danger ».
3. **Widget** : l'app écrit un instantané JSON dans le groupe d'apps ; le
   widget le lit. Les appuis passent par `ToggleHabitWidgetIntent`
   (`LiveActivityIntent`, exécuté dans le processus de l'app).
4. **Lecture** : les calculs passent par `Habit.snapshot` (valeur `Sendable`
   du domaine) puis `StatisticsCalculator` / `SchedulingEngine`.

### Limites de l'environnement d'audit

- La machine d'audit est sous Linux : **seul le domaine (`Sources/Domain`)
  peut être compilé et testé localement**. Les vues, services, widgets et
  intents ne sont compilés que par Codemagic (macOS, Xcode).
- Les versions 1.6.0, 1.7.0 et 1.8.0 (environ 5 000 lignes) **n'ont encore
  jamais été compilées** pour iOS : leurs builds ont été annulés avant de
  démarrer. Le build 1.8.0 est en file d'attente.
- Aucun profilage Instruments n'est possible ; les mesures de performance
  ci-dessous portent sur le domaine, en configuration Release, sous Linux.

## 2. Problèmes identifiés

### Critique

**C1 — Stockage de secours en mémoire silencieux.**
`ModelContainerFactory.makeWithFallback()` démarre en mémoire si SwiftData
échoue (migration, disque). L'utilisateur voit une app vide, sans aucun
avertissement, et :
- la sauvegarde automatique hebdomadaire peut écrire une sauvegarde **vide**
  et supprimer la plus ancienne des 5 conservées ;
- l'instantané du widget, les rappels et les badges sont recalculés sur des
  données vides ;
- tout ce qui est saisi pendant la session est perdu à la fermeture.

Il ne détruit pas la base sur disque, mais aggrave et masque l'incident.

**C2 — Trois versions jamais compilées.** Environ 5 000 lignes d'interface,
de widgets et d'intents n'ont été vérifiées que syntaxiquement. Rien ne peut
être livré avant un build Codemagic réussi.

**C3 — Droits (entitlements) absents de l'IPA (à confirmer sur l'appareil).**
Le build Release force `CODE_SIGN_ENTITLEMENTS=""` et
`CODE_SIGNING_ALLOWED=NO`. L'IPA ne déclare donc ni le groupe d'apps ni
HealthKit. Si SideStore ne les ajoute pas lui-même :
- le widget n'affiche que l'aperçu ;
- les appuis sur le widget n'atteignent jamais l'app ;
- Santé refuse l'accès.

À vérifier sur l'iPhone avant toute modification de la chaîne de signature.

### Élevée

**E1 — Calculs lourds sur le fil principal à chaque interaction.**
Mesures (domaine, Release, Linux, 20 habitudes × 2 ans d'historique) :

| Calcul | Durée | Appelé |
| --- | ---: | --- |
| `StatisticsCalculator.aggregate` | 315 ms | dans le `body` du tableau de bord **et** à chaque mise à jour du widget |
| `AchievementCalculator.unlockedIDs` | 596 ms | à chaque changement de données |
| `InsightsEngine.insights` | 66 ms | dans le `body` de Progrès, à chaque rendu |
| `YearReviewBuilder.review` | 499 ms | dans le `body` du récap annuel |
| `StatisticsCalculator.globalStreaks` | **3 ms** | — |

Un appui sur une habitude enchaîne plus d'une seconde de calcul pour un
utilisateur de longue date. La cause principale : `Calendar.startOfDay`
(≈ 6 µs) est rappelé sur des dates déjà normalisées dans les boucles
journalières. Par ailleurs, le tableau de bord et le widget n'ont besoin que
de la série, que `globalStreaks` calcule 100 fois plus vite avec un résultat
identique.

**E2 — Replanification des rappels non sérialisée.**
`NotificationService.reconcile` supprime puis ajoute les requêtes avec des
`await` intermédiaires. Deux appels concurrents (lancement et passage au
premier plan) peuvent s'entrelacer, laissant des rappels en double ou
manquants.

**E3 — Reconstruction répétée des instantanés.**
`Habit.isDue(on:)` reconstruit un `HabitSnapshot` complet (décodage de 4 à 5
blocs JSON, parcours de toutes les validations) à chaque appel. Le tableau de
bord évalue `dueHabits` environ 6 fois par rendu.

### Moyenne

- **M1 — Vues trop longues** : `HabitDetailView` (1 388 lignes),
  `HabitEditorView` (1 025), `SettingsView` (795), `WorkoutSessionView` (709).
- **M2 — Modèle et service monolithiques** : `Habit.swift` (903 lignes) et
  `HabitService.swift` (815) mélangent minuteur, quantité, séance, limite,
  habitudes à arrêter et vacances.
- **M3 — Règles de mode dispersées** : des tests comme
  `completionMode == .quit || completionMode == .limit` sont répétés dans
  une dizaine de fichiers. Exemple de défaut : le widget inverse visuellement
  l'état d'une habitude « à arrêter » lors d'un appui, alors que l'action
  n'est pas exécutée.
- **M4 — Code mort** :
  - `AppFormatters.greeting` et `weekdayLong` ;
  - `AppRouter.showHabits` ;
  - `SchedulingEngine.cappedCompletions` ;
  - `HabitVacation.intersects` ;
  - `AutoBackupService.clearExternalFolder`, jamais branché à l'interface : on
    ne peut pas retirer le dossier externe.
- **M5 — Version dupliquée** dans `project.yml` et en valeur de repli dans
  `SettingsView` et `BackupService`.
- **M6 — Aucun outil de formatage ni de lint** : 430 écarts `swift-format`
  avec une configuration adaptée au style du projet.
- **M7 — Tests manquants** :
  - aller-retour de sauvegarde avec les champs 1.6 à 1.8 ;
  - équivalence des optimisations du domaine ;
  - enchaînement d'habitudes ;
  - vacances globales.
- **M8 — Pas de schéma SwiftData versionné.** Les ajouts de propriétés avec
  valeur par défaut migrent automatiquement, mais une migration plus complexe
  n'aurait aucun filet. Introduire `VersionedSchema` a posteriori est risqué
  (voir § 4).

### Faible

- **F1** : formatage hétérogène (indentation, virgules finales, ordre des imports).
- **F2** : nombre de tests écrit à la main dans le README, qui dérive.
- **F3** : déballages forcés d'URL et d'UUID littéraux. Ils sont sûrs mais à
  documenter.

## 3. Sécurité

| Point | Constat |
| --- | --- |
| Secrets | Aucun secret dans le dépôt ni dans l'historique Git (recherche effectuée). `.gitignore` couvre certificats, profils et `.env`. Le jeton Codemagic reste hors dépôt. |
| Réseau | Aucun appel réseau, aucune télémétrie, aucune dépendance tierce. |
| Permissions | Notifications (demandées à l'usage), Santé en lecture seule (textes d'usage présents), Live Activities. Aucune permission superflue. |
| Stockage local | Base SwiftData et sauvegardes JSON dans le bac à sable, avec la protection de données iOS par défaut (jusqu'au premier déverrouillage). Le journal et les humeurs sont personnels. Passer en `.complete` casserait les actions de l'écran verrouillé (Live Activity, widget) : non retenu. |
| Fichiers partagés | `UIFileSharingEnabled` expose `Documents/Sauvegardes` dans Fichiers. C'est voulu (sauvegarde automatique), à documenter pour l'utilisateur. |
| Entrées externes | Liens profonds : schéma vérifié, UUID validés, navigation uniquement. Import de sauvegarde : décodage strict, version contrôlée, valeurs bornées à la restauration, annulation (`rollback`) en cas d'échec. |
| Siri / Raccourcis | Valider une habitude ou ajouter une quantité fonctionne sans déverrouillage (comportement par défaut d'iOS). Risque faible, à documenter. |

## 4. Plan de refactorisation

Ordre choisi pour limiter le risque : on ne refactorise pas massivement du
code qui n'a jamais été compilé. Chaque étape se termine par `swift test` et
une vérification syntaxique de tous les fichiers. Les étapes qui touchent
l'interface sont validées par Codemagic.

| Étape | Fichiers | Changement | Risque |
| --- | --- | --- | --- |
| 0 | — | Attendre le build 1.8.0, corriger les erreurs de compilation | Bloquant |
| 1 | `ModelContainerFactory`, `AppEnvironment`, `AutoBackupService`, `RootView` | Mode « stockage de secours » détecté : bandeau d'alerte, sauvegarde automatique désactivée | Faible |
| 2 | `StatisticsCalculator`, `SchedulingEngine`, `HabitSnapshot`, `Achievements` | Supprimer les normalisations redondantes dans les boucles, avec un test d'équivalence | Moyen (couvert par 36 tests de statistiques) |
| 3 | `DashboardView`, `WidgetUpdater`, `StatisticsViewModel` | Série via `globalStreaks`, constats calculés une fois par rafraîchissement | Faible |
| 4 | `NotificationService` | Sérialiser `reconcile` | Faible |
| 5 | `HabitSnapshot` (domaine), appelants | Propriétés de mode (`isAutoValidated`, `tracksQuantity`…), correction du widget | Faible |
| 6 | `Habit.swift`, `HabitService.swift` | Découpage en extensions par fonctionnalité (déplacements purs) | Faible |
| 7 | Code mort, version, dossier externe | Suppressions vérifiées, `AppInfo` centralisé, bouton « Retirer le dossier » | Faible |
| 8 | `.swift-format`, `scripts/check.sh`, CI | Configuration, formatage, lint dans la CI | Faible |
| 9 | Tests | Aller-retour de sauvegarde 1.8, équivalence, enchaînements, vacances | — |
| 10 | Vues longues | Extraction de sous-vues autonomes (détail, réglages) | Moyen sans compilateur local : à faire après un build vert |

Non retenu, avec justification :
- **`VersionedSchema` SwiftData.** Une description du schéma v1 qui ne
  correspondrait pas exactement à la base existante ferait échouer la
  migration, donc déclencherait C1. À faire seulement à la prochaine
  modification non triviale du schéma, testée sur une copie réelle de la base.
- **Modification de la signature CI (C3).** Elle dépend du comportement de
  SideStore : à décider après vérification sur l'appareil.
- **SwiftLint.** Il ajouterait une dépendance Homebrew à la CI pour un gain
  faible par rapport à `swift-format`, inclus dans la chaîne d'outils Swift.

## 5. Suivi

Mis à jour au fil de l'implémentation : voir `docs/AUDIT-RAPPORT.md`.
