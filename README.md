# HabitFlow

Application iOS native de suivi d'habitudes, écrite en Swift 6 avec SwiftUI et
SwiftData. L'interface est intégralement en français, fonctionne hors ligne et
ne dépend d'aucun service externe.

- Identifiant de bundle : `fr.arthurp.habitflow`
- Cible : iPhone, iOS 17.0 ou ultérieur (optimisée pour iPhone 12 mini)
- Langage : Swift 6, concurrence stricte
- Interface : SwiftUI, SF Symbols, SF Pro, couleurs système
- Persistance : SwiftData
- Graphiques : Swift Charts
- Rappels : notifications locales via `UserNotifications`
- Widget : WidgetKit et App Group
- Live Activity : ActivityKit et Dynamic Island
- Génération du projet : XcodeGen
- Intégration continue : Codemagic (IPA pour SideStore)

> État de validation : les calculs métier sont testés sous Linux avec Swift
> 6.4 (`scripts/check.sh` : 74 tests, 0 échec). La compilation iOS et les
> tests SwiftData sur simulateur sont exécutés par Codemagic à chaque build.
> L'installation sur iPhone n'est pas vérifiable depuis l'environnement de
> développement de ce dépôt. Voir la section « Limites connues ».
>
> Version 1.8.1 (build 10) : audit technique. Calculs de statistiques 2 à 3
> fois plus rapides, base illisible signalée sans rien écraser, échecs de
> sauvegarde affichés, rappels synchronisés sans chevauchement, IPA SideStore
> avec entitlements pour le widget. Détails dans `docs/AUDIT-RAPPORT.md`.
>
> Version 1.8.0 (build 9) : programmes d'exercices, « Ton année »,
> alerte série en danger, habitudes avec limite, Centre de contrôle.
>
> Version 1.7.0 (build 8) : séance sur l'écran verrouillé, Siri, mode
> « au max », échauffement, habitudes à arrêter, enchaînements, constats,
> widgets Série et Séance, vacances globales, couleurs et icônes.
>
> Version 1.6.0 (build 7) : repos et progression automatique dans les
> séances, performances, rotation de séances, objectifs à échéance, rappels
> adaptatifs, widget et notifications enrichis, résumé mensuel à partager,
> sauvegarde automatique.
>
> Version 1.5.0 (build 6) : habitudes « Séance » (plusieurs exercices en une
> habitude, séance guidée) et interface allégée.
>
> Version 1.4.0 (build 5) : journal (note et humeur), modèles d'habitudes,
> habitudes à quantité, jokers de série, catégories et réorganisation, moments
> de la journée, badges, bilan hebdomadaire, synchronisation Santé et widget
> interactif.

## Sommaire

1. [Fonctionnalités](#fonctionnalités)
2. [Structure du projet](#structure-du-projet)
3. [Architecture et règles métier](#architecture-et-règles-métier)
4. [Prérequis](#prérequis)
5. [Générer et lancer le projet sur macOS](#générer-et-lancer-le-projet-sur-macos)
6. [Tests](#tests)
7. [Compilation Codemagic et installation avec SideStore](#compilation-codemagic-et-installation-avec-sidestore)
8. [Données et confidentialité](#données-et-confidentialité)
9. [Utilisation quotidienne](#utilisation-quotidienne)
10. [Dépannage](#dépannage)
11. [Limites connues](#limites-connues)
12. [Publication sur GitHub](#publication-sur-github)

## Fonctionnalités

### Nouveautés 2.0.0

- **Nouvelle interface** « papier et sauge » sur tous les écrans, widgets
  compris : fond chaud, cartes cernées d'un filet, une seule couleur
  d'accent, chiffres en SF Pro Rounded.
- **Aujourd'hui** s'ouvre sur une carte « 3 sur 5 » avec la phrase du jour,
  la série et un anneau ; les habitudes faites passent au second plan.
- **Design system centralisé** (`Sources/DesignSystem/`) : couleurs, typo,
  espacements, rayons, boutons, cartes, messages, états vides. Détails et
  contrastes dans [docs/DESIGN.md](docs/DESIGN.md).
- Texte toujours lisible sur la couleur d'une habitude ; zones tactiles de
  44 points ; « Réduire les animations » respecté ; Liquid Glass sur iOS 26
  pour les éléments flottants.

### Nouveautés 1.9.0

- **Créneau horaire** : une habitude peut n'être validable qu'avant, après
  ou entre deux heures (« avant 8:00 »).
- **Widget « Une habitude »** : série, 7 derniers jours et bouton de
  validation pour l'habitude choisie.
- **Mois par mois** dans Progrès : réussite du mois comparée au précédent,
  habitude par habitude.

### Nouveautés 1.8.0

- **Programmes tout prêts** (remise en forme, abdos, haut/bas du corps,
  cardio, test de max) et conseil « Comment faire ? » pendant la séance.
- **Ton année** : récapitulatif annuel partageable en image (validations,
  jours actifs, meilleur mois, habitude phare, exercice favori), mis en avant
  dans Progrès en décembre et début janvier.
- **Série en danger** : une alerte à 20 h 30, seulement si une série de
  3 jours ou plus risque de casser (désactivable dans Réglages).
- **Habitudes avec limite** (« 2 cafés maximum ») : la journée est réussie
  tant que la limite est respectée.
- **Centre de contrôle et bouton Action** (iOS 18) : « Prochaine habitude »
  et « Lancer la séance ».

### Nouveautés 1.7.0

- **Séance sur l'écran verrouillé et dans la Dynamic Island** : exercice en
  cours, compte à rebours du repos et bouton « Fait » sans déverrouiller.
- **Siri et Raccourcis** : « Lance ma séance dans HabitFlow », « Ajoute
  <habitude> dans HabitFlow » (quantité).
- **Exercices « au max »** : `max pompes`, `gainage max`… Compteur ou chrono
  montant, record affiché ; alimente les performances et les objectifs.
- **Échauffement et étirements** ajoutables avant et après la séance.
- **Habitudes à arrêter** (tabac, sucre…) : chaque jour sans craquer compte
  tout seul ; « J'ai craqué » remet le compteur à zéro en gardant le record.
- **Enchaînements** : « Ensuite » propose l'habitude suivante dès qu'une
  habitude est validée.
- **Constats** dans Progrès : moment de la journée, week-end, meilleur jour,
  tendance et lien avec l'humeur.
- **Widgets** : Série (écran verrouillé et accueil) et Séance (moyen/grand,
  exercice suivant validable).
- **Vacances** pour toutes les habitudes d'un coup, avec date de retour.
- **Couleur d'accent** et **icônes alternatives** dans les réglages.

### Nouveautés 1.6.0

- **Séance guidée revue** : boutons contrastés et libellés, nombre de
  répétitions affiché en grand et ajustable (−/+) si l'on a fait plus ou
  moins que prévu.
- **Repos entre les étapes** (30 s par défaut, réglable, +15 s possible) avec
  son et vibration à la fin.
- **Progression automatique** (option) : toutes les 3 séances terminées,
  l'app propose +10 % de répétitions et quelques secondes de plus.
- **Performances** : chaque étape enregistre ce qui a vraiment été fait ; la
  fiche affiche un graphique par exercice et le record.
- **Rotation** : plusieurs séances dans une habitude (« Haut du corps »,
  « Bas du corps »…), qui s'enchaînent à chaque séance faite.
- **Objectif à échéance** : un nombre de validations ou un record d'exercice
  à atteindre avant une date, avec le rythme nécessaire.
- **Rappels** : heure adaptée à vos horaires de validation (option) ; actions
  « Ajouter » pour les quantités, « Commencer la séance » et « Séance faite »
  pour les séances. Les rappels d'un jour déjà validé ne sont pas envoyés.
- **Widget** : pour une séance, affiche l'exercice suivant ; le cercle valide
  l'exercice suivant.
- **Résumé du mois** : une image à partager depuis Progrès.
- **Sauvegarde automatique** hebdomadaire dans Fichiers > HabitFlow >
  Sauvegardes, et dans un dossier choisi (par exemple « Sur mon iPhone »),
  conservé même si l'app est supprimée.

### Nouveautés 1.5.0

- **Séance** : un nouveau type d'habitude qui regroupe plusieurs exercices,
  en répétitions (« 20 pompes ») ou en durée (« 1 min de gainage »), avec des
  séries. Saisie rapide : taper « 20 pompes, 20 squats, 1 min de gainage »
  crée les trois exercices. Un appui sur la ligne du jour lance la séance
  guidée plein écran (bouton « Fait », compte à rebours, reprise possible) ; la
  séance terminée valide l'habitude.
- **Interface allégée** : trois onglets (Aujourd'hui, Habitudes, Progrès) ;
  les Réglages s'ouvrent depuis l'icône engrenage et le Calendrier depuis
  Progrès. Le tableau de bord tient en une ligne de résumé et la liste du
  jour ; la fiche d'une habitude regroupe ses chiffres sur une seule carte et
  range Modifier / Pause / Supprimer dans le menu « … » ; l'éditeur replie les
  réglages secondaires dans « Plus d'options ».

### Nouveautés 1.4.0

- **Journal** : après une validation, une note et une humeur (5 niveaux)
  peuvent être ajoutées depuis la fiche ou le menu contextuel du tableau de
  bord. Elles apparaissent dans l'historique et dans la sauvegarde.
- **Modèles** : 15 habitudes prêtes à l'emploi (eau, pas, lecture, méditation,
  sport…), proposées à la création et entièrement modifiables.
- **Quantité** : un objectif chiffré avec unité et pas (« 8 verres »,
  « 20 pages »). Le bouton « + » de la ligne ajoute un pas ; la fiche propose
  −, +, multiples, « atteindre l'objectif » et remise à zéro.
- **Jokers de série** : jusqu'à 5 par mois et par habitude (2 par défaut,
  réglable). Un joker couvre un jour manqué des 14 derniers jours : il ne
  compte ni comme réussite ni comme échec.
- **Catégories et ordre** : filtres par catégorie sur le tableau de bord,
  glisser-déposer dans l'onglet Habitudes (« Modifier »).
- **Moments de la journée** : matin, après-midi, soir ; le moment en cours
  s'affiche en premier.
- **Badges** : 17 badges calculés sur l'historique réel (validations, séries,
  journées parfaites, journal), avec une célébration au déblocage.
- **Bilan hebdomadaire** : page consultable semaine par semaine et
  notification optionnelle le dimanche à 19 h.
- **Santé** : une habitude à quantité peut lire pas, minutes d'exercice, de
  pleine conscience, énergie active, distance ou étages. La lecture est faite à
  l'ouverture ; une saisie manuelle plus élevée est conservée.
- **Widget interactif** : le cercle de chaque ligne valide, ajoute un pas ou
  démarre/met en pause le minuteur sans ouvrir l'app.

### Aujourd'hui

- Tableau de bord du jour avec anneau de progression.
- Nombre d'habitudes actives, validées et restantes.
- Série globale en cours et meilleure série.
- Validation en un geste, avec retour haptique.
- Plusieurs validations possibles dans la même journée lorsque l'objectif
  quotidien est supérieur à un.
- État « journée de repos » lorsqu'aucune habitude n'est prévue.
- Création rapide d'une habitude depuis l'écran principal.

### Habitudes

- Création, modification et suppression d'habitudes.
- Cinq fréquences : quotidienne, jours précis, objectif hebdomadaire, toutes
  les N semaines et objectif mensuel.
- Objectif quotidien de 1 à 50 validations pour les habitudes quotidiennes et
  à jours précis. Objectif libre par cycle de 1 à 12 semaines ou par mois.
- Jours d'exception et périodes de vacances exclus des occasions prévues, des
  séries et des taux de réussite.
- Deux modes de validation : simple ou minuteur.
- Minuteur avec démarrage, pause, reprise et ajustement manuel du temps.
- Icône SF Symbols choisie dans un catalogue rechercheable, ou lettre
  personnalisée de un à deux caractères.
- Couleur choisie dans la palette de base ou avec un sélecteur de couleur
  exact.
- Description et objectif libres (durée, distance, quantité, etc.).
- Mise en pause et réactivation sans perdre l'historique.
- Suppression en cascade des validations associées.
- Tri stable par ordre de création et ordre personnalisé.

### Progrès

- Vue d'ensemble : validations, taux de réussite, séries.
- Les validations multiples d'une même journée sont comptées séparément.
- Progression de la semaine et du mois.
- Graphique d'activité sur 7, 30 ou 90 jours (validations et occasions prévues).
- Histogramme des huit dernières semaines.
- Statistiques annuelles : heatmap des douze derniers mois, activité
  quotidienne sur 365 jours, meilleur jour de la semaine et tendance mensuelle
  sur douze mois.
- Taux de réussite par jour de la semaine sur la fenêtre choisie.
- Série exprimée en jours, semaines, mois ou cycles selon la fréquence.
- Détail par habitude : taux de réussite, série, record, pause.

### Calendrier

- Grille mensuelle complète, semaine commençant le lundi.
- Code couleur : journée complète, partielle, prévue, future.
- Sélection d'un jour et détail des habitudes concernées.
- Validation ou annulation d'une validation pour un jour passé.
- Navigation mois par mois et retour rapide à aujourd'hui.

### Détail d'une habitude

- Statistiques complètes et historique par jour.
- Heatmap configurable sur 7, 14, 21, 30, 60 ou 90 jours, avec 21 jours par
  défaut.
- Carte de minuteur avec temps cumulé, progression et commandes.
- Minuteur immersif en plein écran : grand anneau, démarrage et pause, ajustement
  par minute, écran maintenu allumé, son discret et retour haptique à l'objectif.
- Nombre de validations du jour ou de la semaine selon la fréquence.

### Réglages

- Thème Système, Clair ou Sombre, mémorisé localement.
- État des autorisations de notifications.
- Explication avant toute demande d'autorisation.
- Accès direct aux réglages iOS en cas de refus.
- Export de toutes les données dans un fichier JSON local.
- Restauration d'une sauvegarde après confirmation, avec conservation des
  identifiants et de l'historique.
- Export de toutes les données dans un fichier JSON local.
- Restauration d'une sauvegarde après confirmation, avec conservation des
  identifiants et de l'historique.
- Réinitialisation des habitudes ou suppression totale des données.
- Informations de version et de confidentialité.

### Rappels locaux

- Heure principale choisie par habitude.
- Pré-notification facultative de 5 à 120 minutes avant l'heure principale.
- Relance facultative toutes les 5 à 120 minutes après l'heure principale.
- Les relances s'arrêtent dès que l'objectif du jour ou de la semaine est
  atteint.
- Jours de rappel déduits de la fréquence :
  - quotidienne : tous les jours ;
  - jours précis : uniquement les jours sélectionnés ;
  - hebdomadaire, cycle et mensuelle : tous les jours, la répartition restant
    libre sur la période.
- Les jours d'exception et les vacances ne déclenchent aucun rappel.
- Programmation sur un horizon glissant de huit jours pour respecter la limite
  de notifications en attente d'iOS.
- Aucune autorisation demandée au premier lancement.
- Actions directement depuis la notification : `Valider`, `Plus tard (10 min)`
  et, pour les habitudes à minuteur, `Démarrer le minuteur`.
- Réalignement automatique des notifications au lancement, au retour au premier
  plan et après chaque validation.
- Suppression des notifications lors d'une pause, d'une suppression ou d'une
  réinitialisation.

### Widget et Live Activity

- Widget « Aujourd'hui » en petit et moyen format : progression, habitudes
  prévues et validation rapide d'une habitude par lien profond.
- Widget « Semaine » en moyen et grand format : barres quotidiennes, total de
  validations, occasions et taux de réussite.
- Widgets d'écran verrouillé pour « Aujourd'hui » : anneau circulaire, résumé
  rectangulaire et ligne compacte.
- Instantané partagé par App Group (`group.fr.arthurp.habitflow`) : l'extension
  ne dépend ni de SwiftData ni de l'ouverture de l'application.
- Live Activity du minuteur sur l'écran verrouillé et dans le Dynamic Island,
  avec temps écoulé, objectif et anneau de progression.
- Démarrage, pause et fin automatique de la Live Activity avec le minuteur.
- Repli propre sur un contenu d'exemple si l'instantané partagé est absent.

### Siri, Raccourcis et bouton Action

- App Intents en français pour valider une habitude, démarrer un minuteur et
  ouvrir la journée.
- Choix de l'habitude parmi les habitudes actives, avec noms et symboles.
- Validation exécutée en arrière-plan, sans ouvrir l'application.
- Démarrage du minuteur qui ouvre directement le minuteur immersif.
- Raccourcis proposés automatiquement dans l'application Raccourcis et par Siri.
- Liens profonds `habitflow://today`, `habitflow://habit/<uuid>` et
  `habitflow://timer/<uuid>` pris en charge à froid comme à chaud.

### Interface

- Design system décrit dans [docs/DESIGN.md](docs/DESIGN.md).
- Mode clair et mode sombre automatiques.
- Dynamic Type respecté, y compris sur iPhone 12 mini.
- Zones tactiles d'au moins 44 points.
- Libellés d'accessibilité en français.
- Aucun emoji dans l'application.
- Aucune police ou icône externe.

## Structure du projet

```text
habitrack/
├── project.yml                # Spécification XcodeGen
├── codemagic.yaml             # Workflow Codemagic (IPA non signé et IPA SideStore)
├── Package.swift              # SwiftPM limité au domaine (tests Linux)
├── .swift-format              # Règles de format (swift format)
├── README.md
├── .gitignore
├── scripts/
│   └── check.sh               # Vérifications locales : format, syntaxe, tests du domaine
├── docs/
│   ├── AUDIT-RAPPORT.md       # Rapport final de l'audit
│   └── AUDIT.md               # Audit technique et plan de refactorisation
├── Config/
│   ├── HabitFlow-Info.plist
│   ├── HabitFlow.entitlements
│   └── HabitFlowWidget.entitlements
├── Shared/
│   ├── ControlIntents.swift
│   ├── HabitFlowShared.swift  # App Group et instantané du widget
│   ├── LiveActivityAttributes.swift
│   ├── WidgetActions.swift
│   └── WorkoutActivityAttributes.swift
├── Widget/
│   ├── HabitControls.swift
│   ├── HabitFlowWidgetBundle.swift
│   ├── HabitTimerLiveActivity.swift
│   ├── Info.plist
│   ├── SingleHabitWidget.swift
│   ├── StreakWidget.swift
│   ├── TodayWidget.swift
│   ├── WeekWidget.swift
│   ├── WidgetPalette.swift
│   ├── WorkoutLiveActivity.swift
│   └── WorkoutWidget.swift
├── Sources/
│   ├── App/
│   │   ├── AppDelegate.swift
│   │   ├── AppEnvironment.swift
│   │   ├── AppIntents.swift
│   │   ├── AppRouter.swift
│   │   ├── HabitFlowApp.swift
│   │   ├── NotificationActionHandler.swift
│   │   ├── RootView.swift
│   │   └── WidgetActionPerformer.swift
│   ├── Components/
│   │   ├── HabitControls.swift
│   │   └── HabitRow.swift
│   ├── DesignSystem/
│   │   ├── Colors.swift
│   │   ├── Components.swift
│   │   ├── Haptics.swift
│   │   └── Tokens.swift
│   ├── Domain/
│   │   ├── Achievements.swift
│   │   ├── AppCalendar.swift
│   │   ├── BackupFormat.swift
│   │   ├── Goals.swift
│   │   ├── HabitFrequency.swift
│   │   ├── HabitOrganization.swift
│   │   ├── HabitSnapshot.swift
│   │   ├── HabitTemplate.swift
│   │   ├── HabitVacation.swift
│   │   ├── Insights.swift
│   │   ├── SchedulingEngine.swift
│   │   ├── StatisticsCalculator.swift
│   │   ├── StreakFreeze.swift
│   │   ├── Weekday.swift
│   │   ├── WeeklyReport.swift
│   │   ├── Workout.swift
│   │   ├── WorkoutLibrary.swift
│   │   └── YearReview.swift
│   ├── Models/
│   │   ├── Habit.swift
│   │   ├── HabitCompletion.swift
│   │   └── ThemePreference.swift
│   ├── Persistence/
│   │   └── ModelContainerFactory.swift
│   ├── Resources/
│   │   └── Assets.xcassets/
│   ├── Services/
│   │   ├── AchievementCenter.swift
│   │   ├── AutoBackupService.swift
│   │   ├── BackupDocument.swift
│   │   ├── BackupService.swift
│   │   ├── HabitService.swift
│   │   ├── HealthService.swift
│   │   ├── LiveActivityManager.swift
│   │   ├── NotificationService.swift
│   │   ├── PreferencesStore.swift
│   │   └── WidgetUpdater.swift
│   ├── Utilities/
│   │   ├── AppFormatters.swift
│   │   └── AppInfo.swift
│   └── Views/
│       ├── Calendar/
│       │   ├── CalendarView.swift
│       │   └── CalendarViewModel.swift
│       ├── Dashboard/
│       │   └── DashboardView.swift
│       ├── Habits/
│       │   ├── HabitDetailView.swift
│       │   ├── HabitEditorView.swift
│       │   ├── HabitEditorViewModel.swift
│       │   ├── HabitsView.swift
│       │   ├── JournalEditorView.swift
│       │   ├── TemplatePickerView.swift
│       │   ├── TimerFocusView.swift
│       │   ├── WorkoutLibraryView.swift
│       │   └── WorkoutSessionView.swift
│       ├── Motivation/
│       │   ├── AchievementsView.swift
│       │   ├── MonthlySummaryView.swift
│       │   ├── WeeklyReportView.swift
│       │   └── YearReviewView.swift
│       ├── Settings/
│       │   └── SettingsView.swift
│       └── Statistics/
│           ├── StatisticsView.swift
│           └── StatisticsViewModel.swift
└── Tests/
    ├── DomainTests/
    │   ├── BackupFormatTests.swift
    │   ├── FastPathEquivalenceTests.swift
    │   ├── MotivationTests.swift
    │   ├── ProgressionTests.swift
    │   ├── StatisticsCalculatorTests.swift
    │   └── WorkoutTests.swift
    └── HabitFlowTests/
        ├── BackupAndWidgetTests.swift
        └── HabitFlowPersistenceTests.swift
```

Le projet Xcode (`HabitFlow.xcodeproj`) est généré à la demande et n'est pas
versionné.

## Architecture et règles métier

### Séparation des responsabilités

- `Sources/Domain` contient uniquement de la logique pure, sans SwiftUI ni
  SwiftData. Ces fichiers sont compilés par SwiftPM pour permettre les tests
  sous Linux.
- `Sources/Models` contient les modèles SwiftData et leur conversion vers des
  instantanés immuables (`HabitSnapshot`).
- `Shared` contient les modèles Codable partagés par l'application et
  l'extension widget : instantané de la journée et attributs de Live Activity.
- `Widget` contient l'extension WidgetKit : widgets « Aujourd'hui »,
  « Semaine », « Série » et « Séance », Live Activities du minuteur et de la
  séance, contrôles du Centre de contrôle (iOS 18).
- `Sources/Services` contient les écritures SwiftData, les notifications, le
  minuteur, la Live Activity, l'instantané du widget et les préférences.
- `Sources/Views` contient l'interface SwiftUI et les modèles d'écran
  observables.
- `StatisticsCalculator` et `SchedulingEngine` sont les seules sources de
  vérité pour les séries, les échéances et les progressions.

### Calendrier

- Calendrier grégorien, locale `fr_FR`, premier jour de semaine lundi.
- Fuseau horaire de l'appareil.
- Une validation est toujours enregistrée au début de la journée locale.
- Les jours futurs ne sont jamais considérés comme attendus.

### Fréquences

- **Quotidienne** : une ou plusieurs occasions chaque jour à partir de la date
  de création.
- **Jours précis** : une ou plusieurs occasions uniquement les jours
  sélectionnés.
- **Hebdomadaire** : l'objectif est un nombre de validations par semaine. Une
  habitude reste attendue tant que l'objectif de la semaine n'a pas été atteint
  avant le jour courant. Le jour même reste attendu après validation afin que
  le dénominateur de la progression quotidienne ne change pas en cours de
  journée.
- **Toutes les N semaines** : un cycle de 1 à 12 semaines, ancré sur la semaine
  de création, avec un objectif de validations par cycle. La série se compte en
  cycles.
- **Mensuelle** : un objectif de 1 à 31 validations par mois civil. La série se
  compte en mois.
- Les exceptions et les vacances sont retirées des occasions prévues. Une
  période interrompue sans objectif atteint reste neutre : elle ne casse pas la
  série et n'ajoute pas d'échec.

### Modes de validation

- **Simple** : chaque geste ajoute une validation. Une habitude quotidienne ou
  à jours précis est terminée lorsque son objectif quotidien est atteint.
- **Minuteur** : le temps passé est cumulé par jour. Chaque tranche de temps
  égale à la durée configurée ajoute une validation. Le minuteur s'arrête
  automatiquement lorsque l'objectif de la période est atteint.
- Le temps du minuteur est persisté par jour et les validations correspondantes
  sont synchronisées dans l'historique.
- Un ajustement manuel permet d'ajouter ou de retirer du temps si le minuteur
  n'a pas été démarré au bon moment.
- **Quantité** : la quantité est cumulée par jour. Chaque tranche égale à
  l'objectif ajoute une validation (plafonnée à l'objectif quotidien) ; en cas
  de baisse, les validations sans note sont retirées en premier.

### Séries

- Une série quotidienne ou par jours précis compte les occasions consécutives
  dont l'objectif quotidien a été entièrement atteint.
- Une série hebdomadaire, mensuelle ou par cycle compte les périodes
  consécutives dont l'objectif a été atteint, plusieurs validations le même jour
  étant additionnées. L'unité affichée suit la fréquence (jours, semaines, mois
  ou cycles).
- La semaine ou le jour en cours ne casse pas la série tant qu'il reste du
  temps pour valider.
- La série globale compte les jours consécutifs comportant au moins une
  validation, toutes habitudes confondues.

### Pause

- La mise en pause prend effet le jour même : ce jour n'est ni attendu ni
  compté comme un échec.
- Les statistiques sont figées sur la dernière journée active pendant la pause.
- Les jours de pause sont mémorisés dans l'habitude. Après réactivation, ils
  restent exclus des occasions, des séries et des taux de réussite.
- Une semaine, un cycle ou un mois entièrement passé en pause est ignoré dans
  les statistiques de la période.

### Données SwiftData

Deux modèles persistants :

| Modèle | Rôle |
| --- | --- |
| `Habit` | Nom, description, objectif, icône ou lettre, couleur, fréquence, jours, objectif quotidien, hebdomadaire, par cycle ou mensuel, mode et durée du minuteur, rappels avancés, exceptions, vacances, pause, ordre |
| `HabitCompletion` | Jour normalisé, date de création, durée éventuelle du minuteur, relation vers l'habitude |

La relation `Habit.completions` utilise une suppression en cascade. Le conteneur
est créé par `ModelContainerFactory`. En cas d'échec du stockage persistant,
l'application bascule sur un stockage en mémoire plutôt que de planter, sans
supprimer les données existantes.

Les champs ajoutés en 1.1 et 1.2 utilisent des valeurs par défaut et des
stockages optionnels afin de préserver la compatibilité avec un magasin créé par
les versions 1.0.0 et 1.1.0. Les exceptions et les vacances sont encodées en
JSON, comme les jours de pause, pour rester compatibles avec toutes les versions
de SwiftData.

## Prérequis

### Pour compiler l'application

- macOS 14 ou ultérieur.
- Xcode 16 ou ultérieur (Swift 6 et SDK iOS 17+).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) :

```bash
brew install xcodegen
```

- Un compte Apple pour installer sur un appareil physique. Le simulateur ne
  nécessite pas de compte payant.

### Pour exécuter les tests du domaine sous Linux

- Swift 6.0 ou ultérieur.
- Aucun framework Apple propriétaire n'est requis.

## Générer et lancer le projet sur macOS

Depuis la racine du dépôt :

```bash
xcodegen generate --spec project.yml
open HabitFlow.xcodeproj
```

Dans Xcode :

1. Sélectionner le schéma `HabitFlow`.
2. Choisir un simulateur iPhone, par exemple `iPhone 16`.
3. Lancer avec `Cmd + R`.

### Exécution sur un iPhone personnel

1. Brancher l'iPhone et ouvrir Xcode.
2. Dans l'onglet `Signing & Capabilities`, sélectionner votre équipe
   personnelle.
3. Vérifier que le bundle identifier reste `fr.arthurp.habitflow`, ou le
   remplacer par un identifiant unique si nécessaire.
4. Lancer sur l'appareil.
5. Sur iOS 16 et ultérieur, activer le mode développeur dans
   `Réglages > Confidentialité et sécurité > Mode développeur` si demandé.

L'application ne nécessite ni compte, ni serveur, ni connexion Internet.

## Tests

### Vérifications locales sous Linux ou macOS

`scripts/check.sh` enchaîne, sans Xcode :

1. le contrôle du format (`swift format lint --strict`, configuration
   `.swift-format`) ;
2. l'analyse syntaxique de chaque fichier Swift ;
3. la compilation et les tests du domaine (`swift test`) : `Package.swift`
   ne compile que `Sources/Domain` et `Tests/DomainTests`.

```bash
./scripts/check.sh
# Corriger le format :
swift format format -i -r Sources Shared Widget Tests
```

Résultat obtenu le 3 décembre 2026 avec Swift 6.4 sous Linux :

```text
Executed 70 tests, with 0 failures
Test run with 4 tests in 1 suite passed
```

La compilation iOS complète (SwiftUI, SwiftData, widgets) demande Xcode :
elle est faite par Codemagic, avec les tests sur simulateur.

Les tests couvrent notamment :

- séries quotidiennes avec ou sans validation du jour ;
- conservation du record après rupture ;
- années bissextiles et changements de mois ;
- jours précis ;
- objectifs hebdomadaires et semaines incomplètes ;
- objectifs par cycle de plusieurs semaines et objectifs mensuels ;
- objectifs quotidiens multiples et validations répétées le même jour ;
- calcul des échéances quotidiennes, hebdomadaires, par cycle et mensuelles ;
- pause, reprise et exclusion des jours passés en pause ;
- jours d'exception et périodes de vacances ;
- progression quotidienne, hebdomadaire et mensuelle ;
- série globale multi-habitudes ;
- graphiques d'activité et rapport mensuel ;
- réussite par jour de la semaine ;
- bornes des objectifs hebdomadaires, de cycle et mensuels ;
- équivalence des calculs accélérés (sommes cumulées, recherche
  dichotomique) avec le calcul direct, y compris aux changements d'heure.

### Tests SwiftData sur simulateur

Les tests de persistance se trouvent dans `Tests/HabitFlowTests/`. Ils
utilisent Swift Testing et des conteneurs SwiftData en mémoire.

```bash
xcodegen generate --spec project.yml
xcodebuild test \
  -project HabitFlow.xcodeproj \
  -scheme HabitFlow \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath build/DerivedData \
  -resultBundlePath build/HabitFlowTests.xcresult \
  CODE_SIGNING_ALLOWED=NO
```

Ces tests couvrent la création, la modification, la suppression en cascade,
la normalisation des validations, le refus des dates futures, les statistiques
calculées depuis l'historique persisté, les validations multiples, le retrait
de la dernière validation hebdomadaire, le minuteur, les réglages avancés de
rappel et d'apparence, la pause, la mémorisation de toutes les journées d'une
pause de plusieurs jours, la réinitialisation, les habitudes « à arrêter » et
« limite », l'aller-retour d'une sauvegarde avec les réglages récents et
l'affichage immédiat du widget après un appui.

Ils s'exécutent sur Codemagic à chaque build, pas sous Linux.

## Compilation Codemagic et installation avec SideStore

Le workflow `codemagic.yaml` produit deux IPA, sans aucun certificat, profil
de provisionnement ou identifiant Apple stocké dans le dépôt. SideStore
effectue la vraie signature localement sur l'iPhone avec l'identifiant Apple
de l'utilisateur.

- `HabitFlow-sidestore.ipa` (à essayer en premier) : signé « ad hoc » avec les
  entitlements de `Config/`. SideStore y lit le groupe d'apps à créer pour
  partager les données avec le widget (et Santé si le compte le permet).
  SideStore rend ce groupe unique en y ajoutant l'identifiant de l'équipe et
  l'inscrit dans la clé `ALTAppGroups` d'Info.plist, que l'app lit au
  démarrage.
- `HabitFlow-unsigned.ipa` : sans entitlements, comme les versions
  précédentes. Le widget ne peut alors pas lire les données de l'app et Santé
  n'est pas disponible ; tout le reste fonctionne.

### Configurer Codemagic

1. Pousser le dépôt sur GitHub (voir plus bas).
2. Dans Codemagic, ajouter l'application et sélectionner le dépôt GitHub.
3. Vérifier que le fichier `codemagic.yaml` est détecté à la racine.
4. Lancer manuellement le workflow `HabitFlow — build non signé (SideStore)`.
5. Récupérer l'artefact `HabitFlow-sidestore.ipa` (ou `HabitFlow-unsigned.ipa`).

Le workflow :

1. installe XcodeGen ;
2. génère `HabitFlow.xcodeproj` ;
3. résout les dépendances (aucune dépendance externe) ;
4. exécute les tests sur le premier simulateur iPhone disponible ;
5. compile l'application en Release pour `iphoneos` sans signature ;
6. vérifie l'exécutable et l'`Info.plist` ;
7. empaquette `Payload/HabitFlow.app` dans un IPA non signé ;
8. produit la variante signée « ad hoc » avec entitlements ; si cette étape
   échoue, le build continue avec l'IPA non signé.

Une étape informative contrôle aussi le format : elle n'arrête jamais le
build.

### Installer avec SideStore

1. Installer SideStore sur l'iPhone selon sa documentation officielle.
2. Télécharger `HabitFlow-sidestore.ipa` depuis les artefacts Codemagic. Si
   SideStore le refuse, utiliser `HabitFlow-unsigned.ipa`.
3. Ouvrir ou importer l'IPA dans SideStore.
4. Sélectionner l'identifiant Apple utilisé pour la signature locale.
5. Lancer l'installation.
6. Faire confiance au certificat de développeur dans
   `Réglages > Général > VPN et gestion de l'appareil` si iOS le demande.

Un identifiant Apple gratuit impose généralement une limite de sept jours avant
renouvellement, ainsi qu'une limite sur le nombre d'applications signées.
SideStore gère le renouvellement selon sa configuration.

## Données et confidentialité

- Toutes les données restent sur l'iPhone.
- Aucun compte, aucun serveur, aucune télémétrie, aucune publicité.
- Aucune connexion réseau n'est nécessaire au fonctionnement.
- Les notifications sont uniquement locales.
- La suppression totale efface les habitudes, l'historique et les préférences.
- Aucun identifiant Apple ni secret de signature n'est présent dans le dépôt.
- Santé est uniquement lu, jamais écrit, et seulement pour les habitudes liées.

> Le groupe d'apps (widget) et Santé dépendent des entitlements accordés par
> SideStore : ils ne sont demandés qu'avec `HabitFlow-sidestore.ipa`. Sans eux,
> l'app reste utilisable : la quantité se saisit à la main, mais le widget
> n'affiche pas les données de l'app.

## Utilisation quotidienne

1. Ouvrir l'onglet `Aujourd'hui`.
2. Valider les habitudes prévues en touchant le cercle à droite.
3. Consulter la progression et la série globale.
4. Utiliser `Habitudes` pour modifier, mettre en pause ou supprimer une
   habitude.
5. Consulter `Progrès` pour les graphiques et les taux de réussite.
6. Utiliser `Calendrier` pour corriger un oubli sur un jour passé.
7. Configurer le thème et les rappels dans `Réglages`.

## Dépannage

### `xcodegen: command not found`

```bash
brew install xcodegen
```

### Le projet Xcode n'existe pas

Il est généré, pas versionné :

```bash
xcodegen generate --spec project.yml
```

### Erreur de signature sur appareil

- Vérifier qu'une équipe est sélectionnée dans `Signing & Capabilities`.
- Vérifier que le bundle identifier est unique si `fr.arthurp.habitflow` est
  déjà utilisé par un autre certificat.
- Pour Codemagic, conserver la compilation non signée : la signature est faite
  par SideStore.

### Les rappels n'apparaissent pas

- Vérifier `Réglages > HabitFlow > Notifications`.
- Vérifier que l'habitude n'est pas en pause.
- Vérifier que l'heure et les jours de rappel correspondent à la fréquence.
- Revenir dans l'application : les notifications sont réalignées au premier
  plan.

### Les tests SwiftData échouent sur le simulateur

- Vérifier que le schéma `HabitFlow` est bien sélectionné.
- Supprimer `build/` et relancer XcodeGen.
- Vérifier que le simulateur choisi est disponible :

```bash
xcrun simctl list devices available
```

## Limites connues

- Ce dépôt a été préparé sous Linux. La compilation iOS, les aperçus SwiftUI,
  les tests SwiftData sur simulateur et la génération de l'IPA n'ont pas été
  exécutés localement.
- Aucun compte Apple, certificat ou profil n'a été créé. L'installation sur un
  iPhone reste une étape manuelle via SideStore ou Xcode.
- Aucune capture d'écran n'est incluse ; l'icône 1024 × 1024 est générée et
  présente dans le catalogue d'assets.
- Le workflow Codemagic doit être validé sur un runner macOS réel avant de
  considérer l'IPA comme prêt à installer.
- Un identifiant Apple gratuit impose le renouvellement périodique de la
  signature.
- Le widget partage ses données avec l'application via l'App Group
  `group.fr.arthurp.habitflow`. La capacité « App Groups » doit être présente
  dans le profil de signature utilisé par SideStore ou Xcode. Sans elle, le
  widget reste fonctionnel mais affiche son contenu d'exemple.
- Le workflow Codemagic compile sans signature et neutralise volontairement les
  entitlements (`CODE_SIGN_ENTITLEMENTS=""`) : un IPA non signé ne peut pas
  embarquer de profil. SideStore doit réintroduire l'App Group lors de la
  re-signature pour activer le partage des données du widget.
- La Live Activity et le Dynamic Island nécessitent iOS 16.1 ou ultérieur ; le
  projet cible iOS 17.0. Les Live Activities peuvent être désactivées dans les
  réglages iOS.

## Publication sur GitHub

Le dépôt est publié sur GitHub à l'adresse
`https://github.com/arthur-pbty/HabitFlow.git`, sur la branche `main`.

Pour publier une évolution :

```bash
git add .
git commit -m "Description de l'évolution"
git push origin main
```

Vérifier avant chaque push qu'aucun fichier local, certificat ou secret ne
figure dans `git status`.
