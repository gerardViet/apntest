# Guide utilisateur d’APNTest 0.1.0

[Read in English](user-guide.md)

APNTest, anciennement Pixii Studio, est une application Android indépendante pour les appareils Pixii. Elle permet de régler l’exposition, de cadrer, de déclencher à distance et de télécharger le DNG sur un réseau local. La version 0.1.0 est expérimentale. APNTest n’est ni affilié au constructeur ni approuvé par celui-ci.

La configuration de référence associe un **Pixii Max A3410 sous 9.10.16/devel** à un **Motorola Moto G06 sous Android**. Les étapes ci-dessous décrivent ce qui a été observé sur cette configuration. Les autres modèles, les autres versions du logiciel du boîtier et iOS restent à valider. L’interface actuelle est principalement en français. Ce guide reprend les libellés de l’écran.

## Installer sur Android

Aucun APK public n’est distribué pour cette version. Pour compiler et installer un APK debug, prévoyez les éléments suivants.

- Un ordinateur avec Git et Flutter **3.35.7** dans le PATH. Cette version de Flutter inclut Dart **3.9.2**. [Installer Flutter](https://docs.flutter.dev/install) · [Archives du SDK Flutter](https://docs.flutter.dev/install/archive)
- L’environnement Android avec le JDK **17**, la plateforme Android SDK **36**, les Build Tools **35.0.0**, le NDK **27.0.12077973** et les Android SDK Platform-Tools pour `adb`. Installez les composants SDK depuis le gestionnaire de SDK d’Android Studio et vérifiez la configuration avec `flutter doctor`. [Télécharger Android Studio](https://developer.android.com/studio)
- Un téléphone Android compatible Bluetooth Low Energy et un câble USB de données.

Clonez le dépôt public et compilez depuis son dossier `app/`.

```sh
git clone https://github.com/gerardViet/apntest.git
cd apntest/app
flutter pub get --enforce-lockfile
flutter build apk --debug --no-pub
```

Sur le téléphone, activez le débogage USB dans les options pour les développeurs. Branchez-le à l’ordinateur avec un câble USB de données, déverrouillez-le et acceptez l’autorisation de débogage pour cet ordinateur. Avec les outils Android platform-tools installés, exécutez les commandes suivantes depuis le même dossier `app/`, puis ouvrez **APNTest** sur le téléphone.

```sh
adb devices
adb install build/app/outputs/flutter-apk/app-debug.apk
```

Vérifiez que `adb devices` affiche le téléphone à l’état `device` avant l’installation. [Instructions de compilation Android](https://docs.flutter.dev/deployment/android)

APNTest utilise l’identifiant Android `dev.apntest.app`. Les anciennes versions de Pixii Studio utilisent `dev.pixiistudio.app`. Les deux applications peuvent coexister. APNTest demande ses propres autorisations et dispose de son propre stockage privé. Les réglages, journaux et DNG existants restent dans le stockage de l’ancienne application.

<img src="images/user-guide/01-accueil.png" alt="accueil d’APNTest avec Scanner, Connecter et Déconnecter." width="480">

Activez le Bluetooth. Lorsque vous touchez **Scanner**, autorisez l’accès aux appareils à proximité si Android le demande. Sous Android 11 ou antérieur, le scan peut nécessiter l’autorisation de localisation. Le texte de la demande dépend de votre version et de la langue d’Android. [Autorisations Bluetooth sur Android](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions)

<img src="images/user-guide/02-autorisation-bluetooth.png" alt="demande Android d’accès aux appareils à proximité pour APNTest." width="480">

## Connecter le boîtier

1. Allumez le Pixii et gardez-le à proximité du téléphone. Touchez **Scanner**. Si nécessaire, utilisez **Sélectionner le Pixii** pour choisir votre boîtier.
2. Touchez **Connecter**. Attendez l’état **GATT prêt** avant d’envoyer un réglage ou de prendre une photo. Touchez **Déconnecter** en fin de séance.

<img src="images/user-guide/03a-selection-pixii.png" alt="un Pixii dans la liste des candidats Bluetooth, avec son identifiant masqué." width="480">

<img src="images/user-guide/03b-gatt-pret.png" alt="l’état GATT prêt confirme la connexion Bluetooth." width="480">

Les commandes du boîtier passent par Bluetooth. Le Live View, la vérification en galerie et le téléchargement DNG utilisent HTTP sur le Wi-Fi. Connectez le téléphone et le boîtier au même réseau local de confiance. Si **IPv4 effective** reste vide après la connexion Bluetooth, touchez **Status** et attendez l’adresse. Dans **Prise de vue**, touchez **Tester la connexion HTTP**. **Ping HTTP 200** confirme que l’interface HTTP du Pixii est joignable. Le Live View peut encore attendre des images après ce test. HTTP n’est pas chiffré, d’où l’intérêt d’un réseau de confiance.

<img src="images/user-guide/04-test-http.png" alt="le panneau Prise de vue affiche Ping HTTP 200 après le test de connexion locale." width="480">

## Régler les ISO et la correction d’exposition

- **ISO.** Dans **Pilotage ISO**, ouvrez **Choisir une valeur ISO**, sélectionnez une valeur et touchez **Envoyer ISO**. Touchez **Relire les réglages**, puis contrôlez **Dernier ISO reçu** et **ISO relu par settings sync**. Les valeurs 320 et 800 ont été observées dans les essais sur le boîtier de référence. Une relecture vide signifie que l’application n’a pas encore confirmé la valeur.
- **Correction d’exposition.** Dans **Correction d’exposition**, utilisez **Choisir une correction EV**, puis touchez **Envoyer EV** et **Confirmer par settings sync**. Comparez **Correction demandée** et **Bias relu par settings sync**. Une demande à `1` et une relecture à `1.0` correspondent toutes deux à +1 EV. Utilisez **Remettre à zéro** pour demander 0 EV, puis confirmez à nouveau.

<img src="images/user-guide/05-pilotage-iso.png" alt="dans Pilotage ISO, la valeur demandée et la valeur relue sont de 800 ISO." width="480">

<img src="images/user-guide/06-correction-exposition.png" alt="la correction demandée de +1 EV concorde avec la relecture." width="480">

### Essayer le posemètre expérimental

Dans **Posemètre**, **Activer le posemètre** demande une mesure. Dans **Posemètre continu expérimental**, choisissez un **Intervalle**, puis touchez **Démarrer**. Une session dure jusqu’à 60 secondes. Vérifiez l’âge de la mesure affichée. Touchez **Arrêter** avant un déclenchement à distance depuis le panneau **Prise de vue**. L’intervalle règle la fréquence des demandes. Les mesures peuvent s’interrompre alors que les demandes continuent.

<img src="images/user-guide/07-posemetre-continu.png" alt="session de posemètre expérimental active, avec une mesure récente et le compteur de notifications live." width="480">

## Cadrer en Live View Normal

Dans **Live View HTTP**, sélectionnez **Normal**, puis touchez **Démarrer le Live View**. Attendez **Image récente** et vérifiez que l’image suit les mouvements du boîtier. Si HTTP est connecté mais que l’écran reste noir, une demi-pression sur le déclencheur physique a aidé à démarrer le flux lors de l’essai de référence. Touchez **Arrêter le Live View** pour l’arrêter. Une session est limitée à 60 secondes. L’application peut garder la dernière image affichée et l’indiquer par **Dernière image conservée · flux figé ou arrêté**.

<img src="images/user-guide/08-live-view-normal.png" alt="Live View Normal avec un JPEG récent et le bouton d’arrêt." width="480">

### Utiliser le Focus peaking et la Loupe ×3

- **Focus peaking.** Dans **Live View HTTP**, sélectionnez **Focus peaking**. Si le flux est arrêté, touchez **Démarrer le Live View**. Attendez **Flux HTTP Focus peaking** et **Image récente**. Tournez lentement la bague de mise au point sur un sujet aux bords bien contrastés et observez les liserés blancs.
- **Loupe ×3.** Sélectionnez **Loupe ×3** et démarrez le Live View si le flux est arrêté. Attendez **Flux HTTP Loupe ×3** et **Image récente**. Le centre de l’image est agrandi pour faciliter la mise au point. Sélectionnez **Normal** pour retrouver le plein champ.

<img src="images/user-guide/09-focus-peaking.png" alt="image récente en Focus peaking avec liserés blancs sur le sujet." width="480">

<img src="images/user-guide/10-loupe-x3.png" alt="image récente en Loupe ×3, avec agrandissement du centre de la scène." width="480">

## Prendre une photo à distance

Dans **Prise de vue**, choisissez un délai **Attente photo**, par exemple **Attente photo 30 s**, et touchez **Déclencher**. Si le posemètre continu expérimental est actif, arrêtez-le d’abord. Le délai fixe le temps d’attente du nom de la photo. La vitesse d’obturation se règle séparément. Après **ACK · reçu**, attendez **Nom reçu · corrélation temporelle** et l’affichage d’un nom DNG. Ce nom indique que l’application a reçu une confirmation de photo pour la prise. La réponse ATT confirme l’écriture Bluetooth. L’ACK est un acquittement applicatif. La réception du nom DNG confirme la prise pour APNTest.

<img src="images/user-guide/11-declenchement.png" alt="Prise de vue affiche l’ACK et l’arrivée d’un nouveau nom de photo." width="480">

### Déclencher depuis la visée

Pendant le Live View, le bouton **Déclencher** du panneau **Prise de vue** est grisé. Lorsque des images fraîches arrivent en **Normal**, touchez **Déclencher depuis la visée**. APNTest ferme le flux vidéo pour la prise, attend la confirmation et tente de rouvrir le flux dans le temps de session restant. Vérifiez **Dernière photo confirmée**, **Prise et reprise terminées** et **Image récente**. Dans l’essai de référence, le compteur de JPEG a progressé après la réouverture, confirmant l’arrivée de nouvelles images. La visée reprise montre la scène en direct et peut se figer de nouveau même si HTTP reste connecté. La photographie prise est enregistrée séparément au format DNG. Si la session est terminée, démarrez manuellement une nouvelle visée. **Annuler la prise en cours** interrompt la séquence de l’application. Une commande de déclenchement déjà envoyée peut encore être exécutée.

<img src="images/user-guide/11b-declenchement-live-view.png" alt="le Live View Normal a repris après une prise confirmée et reçoit de nouvelles images." width="480">

## Vérifier et télécharger la dernière photo

1. Avec le nouveau nom DNG affiché et HTTP joignable, touchez **Vérifier dans la galerie**. Vérifiez que le résultat affiche le même nom et indique **est présent dans la galerie**. L’application le recherche parmi trois entrées récentes. Cet écran ne permet ni de parcourir les photos ni d’afficher des miniatures.
2. Arrêtez le Live View s’il est actif, puis touchez **Télécharger le DNG**. **Annuler le téléchargement** est disponible pendant le transfert. Attendez **Téléchargement terminé · taille et en-tête contrôlés**. L’application affiche le nombre d’octets, le chemin et l’empreinte SHA-256. Lors de l’essai de référence, la taille correspondait au total annoncé et les contrôles d’en-tête TIFF/DNG et d’empreinte locale ont réussi. La copie transférée sur le Mac s’est ouverte dans le logiciel photographique utilisé pour l’essai.
3. Le fichier est enregistré dans l’espace privé d’APNTest. Cette version ne propose aucun bouton pour partager le DNG ou l’enregistrer dans un dossier de votre choix.

<img src="images/user-guide/12a-verification-galerie.png" alt="le résultat de la vérification confirme la présence du DNG de la dernière prise." width="480">

<img src="images/user-guide/12b-telechargement-dng.png" alt="le téléchargement DNG terminé affiche le nombre d’octets et la confirmation." width="480">

## Exporter un résumé de diagnostic

Dans **Journal**, touchez **Exporter le résumé** pour enregistrer un fichier JSONL filtré dans l’espace privé de l’application. Utilisez **Copier le résumé** pour placer le résumé dans le presse-papiers. **Copier le chemin** copie le chemin du fichier enregistré. Le résumé conserve les types d’événements, les temps relatifs, les longueurs de messages et, selon l’événement, des identifiants de protocole utiles au dépannage.

L’export de recherche privé est réservé aux builds qui activent explicitement l’instrumentation. Cette instrumentation est désactivée par défaut. Gardez les exports de recherche dans un espace privé.

**Relisez intégralement le résumé, ligne par ligne, avant tout partage**, valeurs comprises. Si vous l’avez copié, collez-le d’abord dans un brouillon privé et relisez-le. Évitez de partager le journal brut affiché ou une capture qui n’a pas été relue. Retirez les éléments personnels ou identifiants, notamment les identifiants du boîtier, adresses réseau, noms de photos, horodatages et chemins locaux.

<img src="images/user-guide/13-resume-diagnostic.png" alt="panneau Journal avec Exporter le résumé et Copier le résumé." width="480">

## Fonctionnalités en bref

| Fonction | État sur la configuration de référence |
| --- | --- |
| Bluetooth et HTTP | Découverte, connexion et accès HTTP observés. **Status** peut fournir une adresse si la première lecture Bluetooth n’en donne pas. |
| ISO et correction d’exposition | Changements et relecture observés. Une relecture fraîche peut manquer après un démarrage à froid. |
| Live View Normal | Images fraîches observées. La visée peut démarrer sur un écran noir ou se figer. |
| Déclenchement à distance et reprise du Live View | Confirmation de photo observée. La reprise automatique avec de nouvelles images a été vérifiée en **Normal**. |
| Galerie et transfert DNG | Vérification parmi les entrées récentes et téléchargement observés. Le DNG est enregistré dans l’espace privé de l’application. |
| Résumé de diagnostic | Export et confirmation de copie observés. Relire le contenu intégral avant partage. |
| Posemètre continu | Expérimental. Des mesures répétées ont été observées, avec des interruptions malgré les demandes périodiques. |
| Focus peaking et Loupe ×3 | Liserés blancs et recadrage central observés sur la configuration de référence. Les deux effets peuvent manquer par intermittence. |

## Problèmes connus

- **Posemètre continu expérimental.** Plusieurs mesures fraîches ont été observées pendant une session active. Elles sont arrivées par périodes et se sont arrêtées avant la fin de la session, alors que l’application continuait ses demandes. La dernière mesure reste à l’écran et est signalée comme ancienne lorsqu’elle n’est plus fraîche.
- **Focus peaking et Loupe ×3.** Une image fraîche peut s’afficher sans le liseré ou le grossissement attendu dans le mode choisi. Cela a aussi été observé avec Pixii BLE Probe et avec Chrome en accès HTTP direct. Les deux effets sont revenus après une nuit avec le boîtier éteint, sans changement de l’application ni du firmware du boîtier. La cause reste indéterminée et une extinction prolongée ne garantit pas un rétablissement à chaque fois.

## Dépannage

| Ce que vous voyez | Points à vérifier |
| --- | --- |
| **Scanner** ne trouve aucun boîtier | Vérifiez l’alimentation du boîtier, la distance, le Bluetooth et les autorisations Android. Fermez les autres applications de pilotage. Désactivez temporairement le Bluetooth des autres téléphones susceptibles d’être connectés au Pixii, puis relancez le scan. |
| **GATT prêt** s’affiche mais HTTP échoue | Vérifiez que les appareils peuvent communiquer sur le même réseau local. Essayez **Status** si l’adresse manque, puis **Tester la connexion HTTP**. |
| Les réglages ou les mesures restent vides | Essayez **Relire les réglages** pour les ISO. Vérifiez l’affichage du boîtier si la relecture reste absente. Un flux vidéo actif ne confirme pas la disponibilité des mesures Bluetooth. |
| HTTP fonctionne mais le Live View est noir ou figé | Vérifiez l’indication **Image récente**. Essayez une demi-pression sur le déclencheur physique. Si la session a expiré, sélectionnez **Normal** puis touchez **Démarrer le Live View**. |
| La vérification en galerie ou le téléchargement est indisponible | Attendez le nom du DNG et vérifiez l’accès HTTP. Arrêtez le Live View avant le téléchargement. Si le nom est absent des trois entrées récentes, la vérification en galerie est limitée à cette fenêtre. |

## Projet et assistance

Consultez la feuille de route pour les développements prévus. Utilisez les Issues pour signaler un problème reproductible et les Discussions pour les questions ou les idées lorsque cet espace est disponible. Relisez tout diagnostic avant de le partager publiquement. [Feuille de route](https://github.com/gerardViet/apntest/blob/main/ROADMAP.md) · [Issues](https://github.com/gerardViet/apntest/issues) · [Discussions](https://github.com/gerardViet/apntest/discussions)
