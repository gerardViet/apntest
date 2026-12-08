# APNTest 0.1.0 user guide

[Lire en français](user-guide-fr.md)

APNTest, formerly Pixii Studio, is an independent camera companion for Android. It lets you adjust exposure settings, frame a shot, release the shutter remotely and download the resulting DNG over a local network. Version 0.1.0 is experimental. APNTest is neither affiliated with nor endorsed by the camera manufacturer.

The reference setup is a **Pixii Max A3410 running 9.10.16/devel** with an **Android Motorola Moto G06**. The steps below describe what was observed on that setup. Other Pixii models, firmware versions and iOS remain unverified. The current app interface is mostly in French. This guide uses the labels shown on screen.

## Install on Android

There is no public APK for this version. To build and install a debug APK, have the following ready.

- A computer with Git and Flutter **3.35.7** on its PATH. This Flutter release comes with Dart **3.9.2**. [Install Flutter](https://docs.flutter.dev/install) · [Flutter SDK archive](https://docs.flutter.dev/install/archive)
- The Android toolchain with JDK **17**, Android SDK platform **36**, Build Tools **35.0.0**, NDK **27.0.12077973**, and Android SDK Platform-Tools for `adb`. Install the SDK components from Android Studio’s SDK Manager and run `flutter doctor` to check the setup. [Download Android Studio](https://developer.android.com/studio)
- An Android phone with Bluetooth Low Energy and a USB data cable.

Clone the public repository and build from its `app/` directory.

```sh
git clone https://github.com/gerardViet/apntest.git
cd apntest/app
flutter pub get --enforce-lockfile
flutter build apk --debug --no-pub
```

On your phone, enable USB debugging in Android developer options. Connect it to the computer with a USB data cable, unlock it and accept the debugging prompt for your computer. With Android platform-tools installed, run the following from the same `app/` directory, then open **APNTest** on the phone:

```sh
adb devices
adb install build/app/outputs/flutter-apk/app-debug.apk
```

Check that `adb devices` lists the phone as `device` before installing. [Android build instructions](https://docs.flutter.dev/deployment/android)

APNTest uses Android application ID `dev.apntest.app`. Older Pixii Studio builds use `dev.pixiistudio.app`. The two apps can coexist. APNTest requests its own permissions and has separate private storage. Existing settings, logs and DNG files stay in the older app’s storage.

<img src="images/user-guide/01-accueil.png" alt="APNTest home screen with Scanner, Connecter and Déconnecter." width="480">

Turn on Bluetooth. When you tap **Scanner** (Scan), allow access to nearby devices if Android asks. On Android 11 or earlier, scanning may require location permission. The wording of the prompt depends on your Android version and language. [Android Bluetooth permissions](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions)

<img src="images/user-guide/02-autorisation-bluetooth.png" alt="Android&#x27;s nearby-device permission prompt for APNTest." width="480">

## Connect the camera

1. Turn on the Pixii and keep it near the phone. Tap **Scanner**. If needed, use **Sélectionner le Pixii** (Select the Pixii) to choose your camera.
2. Tap **Connecter** (Connect). Wait for **GATT prêt** before sending a setting or taking a photo. Use **Déconnecter** (Disconnect) when you are done.

<img src="images/user-guide/03a-selection-pixii.png" alt="A Pixii camera in the Bluetooth candidate list, with its identifier masked." width="480">

<img src="images/user-guide/03b-gatt-pret.png" alt="GATT prêt confirms the Bluetooth connection." width="480">

Bluetooth carries camera controls. Live View, gallery verification and DNG downloads use HTTP over Wi-Fi. Connect the phone and camera to the same trusted local network. If **IPv4 effective** is missing after Bluetooth connects, tap **Status** and wait for an address. In **Prise de vue**, tap **Tester la connexion HTTP** (Test HTTP connection). **Ping HTTP 200** confirms that the camera's HTTP interface is reachable. Live View can still wait for images after this check. HTTP is unencrypted, so use a trusted network.

<img src="images/user-guide/04-test-http.png" alt="Prise de vue showing Ping HTTP 200 after testing the local connection." width="480">

## Set ISO and exposure compensation

- **ISO.** In **Pilotage ISO**, open **Choisir une valeur ISO** (Choose ISO), select a value and tap **Envoyer ISO** (Send ISO). Tap **Relire les réglages** (Read settings again) and check **Dernier ISO reçu** and **ISO relu par settings sync**. On the reference camera, 320 and 800 were observed in tests. A blank readback means the setting has yet to be confirmed in the app.
- **Exposure compensation.** In **Correction d’exposition**, use **Choisir une correction EV** (Choose exposure compensation), then tap **Envoyer EV** (Send EV) and **Confirmer par settings sync** (Confirm by reading settings). Compare **Correction demandée** and **Bias relu par settings sync**. A request of `1` and a readback of `1.0` both mean +1 EV. Use **Remettre à zéro** (Reset to zero) to request 0 EV, then confirm again.

<img src="images/user-guide/05-pilotage-iso.png" alt="ISO requested and read back at 800 in Pilotage ISO." width="480">

<img src="images/user-guide/06-correction-exposition.png" alt="Requested exposure compensation of +1 EV matches the readback." width="480">

### Try the experimental meter

In **Posemètre**, **Activer le posemètre** (Activate metering) requests a reading. In **Posemètre continu expérimental**, choose an **Intervalle**, then tap **Démarrer** (Start). A session runs for up to 60 seconds. Check the age of the displayed reading. Use **Arrêter** (Stop) before a regular remote shot. The interval controls how often the app requests a reading. Updates may stop even while those requests continue.

<img src="images/user-guide/07-posemetre-continu.png" alt="Active experimental metering session showing a recent reading and the live notification count." width="480">

## Frame a shot with Normal Live View

Under **Live View HTTP**, select **Normal** and tap **Démarrer le Live View** (Start Live View). Wait for **Image récente** and check that the view follows camera movement. If HTTP is connected and the preview is black, a half-press on the physical shutter button helped start the image stream in the reference test. Tap **Arrêter le Live View** (Stop Live View) to stop. A session is limited to 60 seconds. The app can keep the last frame on screen and labels it **Dernière image conservée · flux figé ou arrêté**.

<img src="images/user-guide/08-live-view-normal.png" alt="Normal Live View showing a recent JPEG and the stop button." width="480">

### Use focus peaking and 3× magnification

- **Focus peaking.** In **Live View HTTP**, select **Focus peaking**. If the stream is stopped, tap **Démarrer le Live View** (Start Live View). Wait until the status shows **Flux HTTP Focus peaking** and **Image récente**. Slowly turn the lens focus ring on a subject with a distinct edge and look for the white outlines.
- **Loupe ×3** (3× magnification). Select **Loupe ×3** and start Live View if it is stopped. Wait for **Flux HTTP Loupe ×3** and **Image récente**. The centre of the frame is enlarged to help check focus. Select **Normal** to return to the full view.

<img src="images/user-guide/09-focus-peaking.png" alt="Recent Focus peaking frame showing white outlines on the subject." width="480">

<img src="images/user-guide/10-loupe-x3.png" alt="Recent Loupe ×3 frame showing an enlarged crop of the centre of the scene." width="480">

## Take a photo remotely

In **Prise de vue**, choose an **Attente photo** value, for example **Attente photo 30 s**, and tap **Déclencher** (Take photo). If the experimental continuous meter is active, stop it first. The wait setting controls how long the app waits for the photo name. Shutter speed is set separately. After **ACK · reçu**, look for **Nom reçu · corrélation temporelle** and a DNG name. The name is the app’s confirmation that a photo was reported for the shot. The ATT response confirms the Bluetooth write. The ACK is an application-level acknowledgement. The DNG name confirms the shot in APNTest.

<img src="images/user-guide/11-declenchement.png" alt="Prise de vue showing the ACK and the arrival of a new photo name." width="480">

### Shoot from Live View

While Live View is running, **Déclencher** (Take photo) in **Prise de vue** is disabled. With fresh images in **Normal**, tap **Déclencher depuis la visée** (Take photo from Live View). APNTest closes the video stream for the shot, waits for confirmation and attempts to reopen the stream within the remaining session time. Check **Dernière photo confirmée**, **Prise et reprise terminées** and **Image récente**. In the reference test, the JPEG count increased after reopening, confirming that new frames arrived. The resumed preview shows the live scene and can freeze again while HTTP stays connected. The captured photograph is stored separately as a DNG. If the session has ended, start a new Live View manually. **Annuler la prise en cours** (Cancel current shot) cancels the app’s sequence; a shutter command already sent may still take effect.

<img src="images/user-guide/11b-declenchement-live-view.png" alt="Normal Live View has resumed after a confirmed shot and is receiving fresh frames." width="480">

## Verify and download the last photo

1. With the new DNG name visible and HTTP working, tap **Vérifier dans la galerie** (Check gallery). Check that the result names the same DNG and says **est présent dans la galerie**. The app looks for the name among three recent entries. This screen does not browse photos or show thumbnails.
2. Stop Live View if it is active, then tap **Télécharger le DNG** (Download DNG). During transfer, **Annuler le téléchargement** (Cancel download) is available. Wait for **Téléchargement terminé · taille et en-tête contrôlés**. The app shows the byte count, path and SHA-256 fingerprint. The reference download matched the reported transfer size and passed the TIFF/DNG header and local fingerprint checks. The copy transferred to the Mac opened in the photo software used for the test.
3. The file is stored in APNTest’s private app space. This version has no button to share a DNG or save it to a folder you choose.

<img src="images/user-guide/12a-verification-galerie.png" alt="Galerie result confirms that the last shot&#x27;s DNG is present." width="480">

<img src="images/user-guide/12b-telechargement-dng.png" alt="Completed DNG download showing the byte count and confirmation." width="480">

## Export a diagnostic summary

In **Journal**, tap **Exporter le résumé** (Export summary) to save a filtered JSONL file in the app’s private space, or **Copier le résumé** (Copy summary) to put the summary on the clipboard. **Copier le chemin** (Copy path) copies the saved file’s path. The summary records event types, relative times, message lengths and, where applicable, protocol identifiers useful for troubleshooting.

The private research export is available in builds that explicitly enable instrumentation. Instrumentation is disabled by default. Keep research exports in private storage.

**Review the entire summary line by line before sharing**, including field values. If you copied it, paste it into a private draft first and review it there. Avoid sharing the raw on-screen journal or an unreviewed screenshot. Remove any personal or identifying details, including device identifiers, network addresses, photo names, timestamps and local paths.

<img src="images/user-guide/13-resume-diagnostic.png" alt="Journal section showing Exporter le résumé and Copier le résumé." width="480">

## Feature summary

| Feature | Status on the reference setup |
| --- | --- |
| Bluetooth and HTTP | Discovery, connection and HTTP reachability observed. **Status** can supply an address when the first Bluetooth address reading is unavailable. |
| ISO and exposure compensation | Changes and readback observed. Fresh readback can be unavailable after a cold start. |
| Normal Live View | Fresh images observed. The preview may start black or freeze. |
| Remote shutter and Live View recovery | Photo confirmation observed. Automatic recovery with new frames was verified in **Normal**. |
| Gallery and DNG transfer | Recent-entry check and download observed. The DNG is saved in private app storage. |
| Diagnostic summary | Export and clipboard confirmation observed. Inspect the complete content before sharing. |
| Continuous metering | Experimental. Repeated readings were observed but can stop despite periodic requests. |
| Focus peaking and 3× magnification | White outlines and a central crop were observed on the reference setup. Both effects may fail intermittently. |

## Known issues

- **Posemètre continu expérimental (continuous metering).** Multiple fresh readings were observed during an active session. Updates arrived in bursts and stopped before the session ended, even though the app kept requesting them. The last reading remains on screen and is marked as old when it is no longer fresh.
- **Focus peaking and Loupe ×3.** A fresh image can still lack the effect expected for the selected mode, whether that is the focus outline or magnification. This was also observed with Pixii BLE Probe and with Chrome using direct HTTP access. Both effects returned after the camera was left powered off overnight, with no change to the app or camera firmware. The cause remains undetermined, and a prolonged shutdown may not restore the effects every time.

## Troubleshooting

| What you see | What to check |
| --- | --- |
| **Scanner** finds no camera | Check camera power, distance, Bluetooth and Android permissions. Close other camera-control apps. Temporarily turn off Bluetooth on other phones that may be connected to the Pixii, then scan again. |
| **GATT prêt** appears but HTTP fails | Check that both devices can reach each other on the same local network. Try **Status** if the address is missing, then **Tester la connexion HTTP**. |
| Settings or metering stay blank | Try **Relire les réglages** for ISO. Check the camera display if the app still has no fresh readback. A working video stream does not confirm that Bluetooth measurements are available. |
| HTTP works but Live View is black or frozen | Check for **Image récente**. Try a half-press on the physical shutter. If the session has expired, select **Normal** and tap **Démarrer le Live View** again. |
| The gallery check or download is disabled | Wait for the DNG name and check HTTP reachability. Stop Live View before downloading. If a name is missing from the three recent entries, the gallery check has a limited search window. |

## Project and support

See planned work in the roadmap. Use Issues to report a reproducible problem and Discussions for questions or ideas when that forum is available. Review diagnostic material before sharing it publicly. [Roadmap](https://github.com/gerardViet/apntest/blob/main/ROADMAP.md) · [Issues](https://github.com/gerardViet/apntest/issues) · [Discussions](https://github.com/gerardViet/apntest/discussions)
