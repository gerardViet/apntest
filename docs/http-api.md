# HTTP API

## Observed on A3410

| Method and path | Observed result |
| --- | --- |
| GET `/api/v1/ping/` | HTTP 200 with a JSON object |
| GET `/api/v1/photos/?index=0&results=3` | Page of photo IDs and metadata |
| GET `/api/v1/thumbnail/?id=P1234567.DNG&b64=1&thumbnail=1` | JSON with a JPEG data URI in a historical browser/client test |
| GET `/media/DCIM/101PIXII/P1234567.DNG` | Download of the selected DNG |
| GET `/api/v1/live/?stream=pixii.mjpeg&peaking=0` | Multipart JPEG stream when the camera delivers frames |

The filename above is synthetic. The current app checks recent gallery entries for a capture result, validates the DNG filename and TIFF header, checks transfer length when available and computes SHA-256. It stages the download and avoids overwriting an existing file. Thumbnail retrieval is documented as an observed camera capability.

The client uses canonical local IPv4 literals and port 80 by default, bypasses proxies and declines redirects. BLE BCE4 and Status provide candidate addresses. In the reported cold-start fallback test, Status supplied the address for a successful ping and a minute of Live View.

## Static analysis

The gallery, video and rendering paths differ across firmware builds. The 9.10.16 comparison found changes to thumbnail filtering and the preview/development routes.

## Unverified

Pagination limits, error contracts, authentication behavior across builds and RAW metadata compatibility need broader testing.
