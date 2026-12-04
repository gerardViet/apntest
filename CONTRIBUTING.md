# Contributing

Write public documentation in English. Describe each interoperability claim as **Observed**, **Static analysis** or **Unverified**. For observations include camera model, firmware, client platform, initial state and result. State whether firmware and restart conditions were independently captured or reported.

Use generated inputs for tests. The BLE suite uses fake peripherals, and HTTP servers bind to loopback. Keep behavior changes focused and run the checks in the README. Review dependency versions and their license files whenever the lockfile changes.

Submit original code and prose you are authorized to share. Share concise diagnostics with relative timings and synthetic examples. Keep camera identifiers, network details, raw payloads, logs, images and firmware artifacts in the private research corpus. See [Security](SECURITY.md).

## Camera compatibility testing

Owners of any Pixii model are welcome to help build the compatibility matrix, especially for configurations with few observations. Report the model and firmware version, the client platform, whether the camera started cold or was already connected, and which actions succeeded or failed. Include the radio version if known. Use the same evidence labels and privacy rules for successful and failed trials. [Camera compatibility](docs/camera-compatibility.md)

By submitting a contribution, you confirm that you have the rights needed to submit it and agree that it may be distributed under the project’s MIT license. Identify any material with separate terms before submitting it. [MIT license](LICENSE)
