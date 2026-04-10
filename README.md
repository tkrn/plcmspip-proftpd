# Polycom / Poly default "PlcmSpIp" FTP provisioning server

Dockerized ProFTPD server with environment-based configuration.

---

## Features

- ProFTPD (Debian 12 slim)
- System user authentication
- Configurable FTP port (`FTP_PORT`)
- Passive mode support (`50100–50200` default)
- Chrooted user directories
- Simple single-container deployment
- Logging to file and to stdout

---

## Environment Variables

| Variable | Default | Description |
|----------|--------|-------------|
| FTP_USER | PlcmSpIp | FTP username |
| FTP_PASS | PlcmSpIp | FTP password |
| FTP_UID | 5000 | User UID |
| FTP_GID | 5000 | User GID |
| FTP_PORT | 21 | FTP control port |
| PASV_MIN_PORT | 50100 | Passive start |
| PASV_MAX_PORT | 50200 | Passive end |
| PASV_ADDRESS | auto | Public IP for NAT |

---

## Build
```bash
docker build -t tkrn/plcmspip-proftpd .