# Fast HDR research

## Observed

The reference A3410 trials establish single-shot capture and DNG transfer. Full-resolution multi-exposure timing has yet to be measured on the reference camera.

## Static analysis and published sensor modes

A3410 firmware analysis identified the IMX410 path and distinct acquisition and DNG conversion stages. The published full-resolution IMX410 modes indicate roughly 24.6–25.5 ms per image in selected 12-bit modes and 52.1 ms in the cited 14-bit mode. A pair of successive exposure starts could fit within 33.3 ms at the nominal 12-bit sensor cadence if measured at the same row. The sensor timing is a feasibility estimate. [Sony IMX410CQK flyer](https://www.sony-semicon.com/files/62/pdf/p-13_IMX410CQK_Flyer.pdf#page=2)

## Unverified

Measure the time between starts at a defined sensor row, integration duration, effective bit depth, per-frame exposure changes and completed RAW availability independently. Establish whether the camera pipeline can sustain full-resolution throughput with distinct settings. Fast HDR remains a research objective.
