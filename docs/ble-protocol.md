# BLE protocol

## Observed

The A3410 was discovered and connected as a GATT peripheral on Android. The probe discovers the BCE3 service, subscribes to BCE4, BCE5, BCE6 and BCE8, and keeps initial reads separate from fresh notifications. Earlier trials attached to a link already present on Android. A reported cold-start trial established a fresh connection and returned a usable IPv4 address in Status despite an unspecified address from BCE4.

The short names below denote the public interface UUID pattern `90f3bceN-ca35-4683-ba86-92e822b2cb42`.

| Suffix | Use in the probe |
| --- | --- |
| 3 | GATT service |
| 4 | IPv4 address |
| 5 | Device state byte |
| 6 | Flow signals and published DNG filename |
| 7 | Command writes |
| 8 | Application notifications, including settings, status and metering |

Commands are ASCII with a trailing NUL. The probe splits writes into chunks of up to 20 bytes. On BCE8 it accumulates fragments up to the NUL delimiter, decodes UTF-8 JSON, and bounds the frame size. JSON may arrive outside a command transaction. A synthetic Status example is `{"status":{"ip_address":"10.231.0.5"}}` followed by NUL, with each fragment supplied independently.

ISO and exposure compensation changes were read back in historical tests. Metering produces independent updates with gaps. An ACK acknowledges progress at the protocol level. For capture, a valid BCE6 file event is followed by a gallery check because the filename message carries no transaction ID.

## Static analysis

The radio bridges GATT exchanges to embedded Linux. Firmware analysis identified a separate data path through a BLE connection-oriented channel. The app uses the GATT notification path for JSON.

## Unverified

The smallest reliable cold-start initialization sequence, sufficient conditions for fresh settings and sustained exposure telemetry, and radio/host combinations across builds remain open.
