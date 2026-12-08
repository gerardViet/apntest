# APNTest

**Explore. Control. Capture.**

APNTest, formerly Pixii Studio, is an independent, community-driven camera companion for Pixii cameras. It aims to help keep these cameras useful over time by documenting how they communicate and giving owners and developers a shared base for maintaining camera workflows. That same work makes room for new photographic tools, from more flexible remote shooting to exposure assistance and faster DNG workflows.

APNTest is neither affiliated with nor officially endorsed by the camera manufacturer. Developers and owners of any Pixii generation are welcome to contribute compatibility observations, documentation, tests, and ideas for photographic features. [Contributing](CONTRIBUTING.md)

## User guides

[User guide (English)](docs/user-guide.md) · [Guide utilisateur (français)](docs/user-guide-fr.md)

## Available in 0.1.0

Version **0.1.0** is experimental. The reference setup is **Android with a Pixii Max A3410 running 9.10.16/devel**. The hardware results below come from earlier tests of the prototype on the reference camera. Some sessions had different starting conditions or an unconfirmed firmware build. [Camera compatibility](docs/camera-compatibility.md)

| Area | Available and observed on the reference hardware | Experimental limits |
| --- | --- | --- |
| BLE and camera settings | Discover and connect, reassemble fragmented JSON notifications, read settings, change ISO and exposure compensation | Fresh settings can remain unavailable after a cold start |
| Exposure metering | Request exposure readings and run the experimental continuous-metering mode | BLE readings can pause or stop, including while Live View keeps delivering images |
| Remote capture and DNG | Trigger a shot, check recent gallery entries for the published filename, and download the DNG | Capture confirmation relies on the filename event and gallery check. The app checks recent entries and does not provide a gallery browser |
| Wi-Fi and local HTTP | Use the IPv4 address from BCE4, fall back to Status, and check HTTP reachability | A reported cold-start trial confirmed the fallback and Live View on that setup |
| Live View | Stream MJPEG in Normal, Focus Peaking and 3× magnification modes. Capture from Live View and reopen the stream | Reopening after capture was observed in Normal mode. Recovery in 3× mode still needs hardware validation |

iOS, compatibility across other camera generations, expanded photographic controls and HDR are future work. [Roadmap](ROADMAP.md)

## Local development

APNTest uses the Android application ID `dev.apntest.app`. Earlier builds used `dev.pixiistudio.app`. Android can install both packages side by side. APNTest requests its own runtime permissions and has separate private storage for settings, logs and downloaded DNG files. Existing private data stays with the earlier package.

Install Flutter with Dart 3.9.2 or newer and configure the Android SDK and Java. From this directory:

```sh
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Detailed research instrumentation is disabled by default. The user guides describe the filtered diagnostic summary and how to review it before sharing. Tests use synthetic inputs, anonymized relative touch traces, mocked BLE or loopback HTTP. For a separately authorized camera session, keep the phone and camera on a trusted local network. The camera media interface uses cleartext HTTP. [Security](SECURITY.md)

## Technical documentation

- [BLE protocol](docs/ble-protocol.md) and [HTTP API](docs/http-api.md)
- [Camera compatibility](docs/camera-compatibility.md)
- [Live View](docs/live-view.md) and [firmware architecture](docs/firmware-architecture.md)
- [HDR research](docs/hdr-research.md)
- [Contributing](CONTRIBUTING.md) and [third-party notices](THIRD_PARTY_NOTICES.md)

Authorized original contributions are licensed under MIT. Third-party components retain their own licenses. [MIT license](LICENSE)
