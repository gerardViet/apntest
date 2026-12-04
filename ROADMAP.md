# Roadmap

## 0.1.0 · Android experiment

Historical prototype trials on the A3410 established BLE connectivity, settings interaction, ISO and exposure compensation, intermittent metering, single-shot remote capture and DNG transfer. Live View recovery after capture was observed in Normal mode. The tests and compatibility notes record the scope and limits of each result. [Camera compatibility](docs/camera-compatibility.md)

## Application and interoperability

- Improve BLE and Wi-Fi connection reliability, including reconnects, timeouts, address changes and recovery after interruption.
- Diagnose cold-start failures affecting settings and exposure telemetry. Test IPv4 acquisition and HTTP reachability independently from BLE readiness.
- Develop an interface designed for shooting and reviewing photos, with diagnostic details accessible when needed.
- Localize the application in English and French, using English as the reference language.
- Bring up iOS and validate BLE permissions, LAN access and connection lifecycle.
- Validate A2572/A2572+, A1571, A1112 and other Pixii configurations by model, firmware and radio build. Verify Live View recovery after capture in 3× mode.

## Planned photographic features

- **Remote shooting** — extend the available single-shot trigger with clearer capture feedback and recovery.
- **Exposure bracketing and HDR** — design bracketed capture and evaluate an HDR workflow.
- **Intervalometer** — schedule frames at defined intervals with predictable cancellation.
- **Exposure assistance and histograms** — build on the experimental meter and study useful exposure indicators.
- **Manual lens library and metadata** — let photographers record lens details for manual lenses.
- **Virtual film rolls and contact sheets** — group photos into rolls and review them as contact sheets.
- **Film-inspired rendering** — explore optional looks for previews or rendered copies.
- **Desktop DNG transfer and Darktable workflow** — evaluate desktop transfer and handoff to Darktable.

## Experimental research

- Measure sensor acquisition timing at a defined sensor row and characterize readout and buffering.
- Study per-frame exposure control and identify when each setting takes effect.
- Characterize the RAW acquisition pipeline independently of DNG conversion.
- Study the roles of the FPGA and DMA in capture, transfer and buffering.
- Assess fast HDR. The experimental target is two, potentially three, full-resolution RAW captures at different exposures, with the first and last exposure starts for the same sensor row roughly **33.3 ms** apart. Measure that interval separately from exposure duration and the time needed to read out and transfer all complete images. Camera-level feasibility has not been demonstrated for either target. The nominal full-resolution sensor modes discussed in the research notes are compatible with the timing estimate for two starts in selected 12-bit modes; three starts would require about 49.3 ms in the fastest mode cited there. [HDR research](docs/hdr-research.md)
