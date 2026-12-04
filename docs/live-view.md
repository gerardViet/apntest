# Live View

## Observed

The A3410 served JPEG frames with a multipart boundary. The 08H historical test decoded 502 × 332 frames in Normal and Focus Peaking modes and 672 × 440 frames in mode 2. The operator reported visible focus outlines and a central crop in the magnification mode.

In 08I, five Normal-mode capture requests were followed by a newly decoded JPEG after the stream was reopened. The prototype stops the stream for capture, waits for the bounded capture flow and attempts to resume within the available session budget. JPEG reception continued in later trials even during gaps in BLE exposure telemetry.

## Static analysis

The HTTP mode selector feeds the preview rendering path. Separate mode branches for magnification and focus aids were identified in selected A3410 builds.

## Unverified

Recovery after capture while magnified, corner selection and behavior across firmware generations need controlled tests. An HTTP success status alone gives no evidence that fresh frames are arriving.
