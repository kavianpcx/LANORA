# LANORA Linux server bundle 2

- The Linux VPS setup uses the host's assigned HTTPS port from `PORT` or `LANORA_HTTPS_PORT`; if neither is set, it asks for the port and prints the exact player URL.
- Port 443 is optional. Automatic certificate issuance uses TCP 80 plus the selected HTTPS port. With an existing trusted certificate, the selected HTTPS port can run without TCP 80 or 443.
- TCP/UDP 11010 remains the EasyTier relay port. The desktop app release version is unchanged.
