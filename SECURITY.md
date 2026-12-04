# Security

Use Pixii Studio on a trusted LAN. The camera media and Live View transport uses cleartext HTTP and has no transport-level confidentiality. The app validates canonical local IPv4 destinations and rejects redirects on its camera HTTP requests.

The in-app diagnostic panel may display local identifiers and camera data. The clipboard and file export actions produce a summary with relative timing and event metadata. Review that summary before sharing. Keep raw traffic, screenshots, camera files, personal addresses, serial numbers, credentials and full local paths private.

## Reporting a vulnerability

During local review, use an existing private channel with the maintainers. If that channel is unavailable, wait until a private reporting route is announced before sharing sensitive details.

Once private vulnerability reporting is enabled for the public repository, use the **Report a vulnerability** button on the repository’s **Advisories** page on GitHub. Include affected versions, impact and a minimal reproduction with synthetic inputs. Keep vulnerability details and attachments out of public issues.
