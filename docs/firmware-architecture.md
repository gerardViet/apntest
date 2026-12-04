# Firmware architecture

## Observed interfaces

The camera presents a BLE command and notification interface and a local HTTP interface. A historical A3410 test linked a BLE capture request to a published filename, a matching gallery entry and a DNG over HTTP.

## Static analysis

The examined A3410 builds suggest the following division of responsibility:

- A radio component carries the BLE interface and exchanges messages with embedded Linux.
- User input and camera state are coordinated by the Linux control layer.
- Acquisition and exposure statistics sit upstream of preview rendering and DNG conversion.
- A publication stage makes completed photos available and signals new files.
- An HTTP component serves the gallery, media and Live View to LAN clients.

The analysis compared selected 9.5.6, 9.7.1 and 9.10.16 Linux images and separate radio artifacts. Component details and routes can change independently of the camera model.

## Unverified

The exact radio build active in every historical trial and the internal scheduling of acquisition, publication and telemetry remain open.
