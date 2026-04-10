#!/bin/bash
set -euo pipefail

# =========================================================
# SAFE DEFAULTS (NEVER ALLOW EMPTY VALUES)
# =========================================================
: "${FTP_USER:=PlcmSpIp}"
: "${FTP_PASS:=PlcmSpIp}"
: "${FTP_UID:=5000}"
: "${FTP_GID:=5000}"

: "${FTP_PORT:=21}"

: "${PASV_MIN_PORT:=50100}"
: "${PASV_MAX_PORT:=50200}"

: "${PASV_ADDRESS:=}"
: "${FTP_ROOT:=/srv/ftp}"
: "${FTP_SHARED:=/srv/ftp/${FTP_USER}}"

# HARD SAFETY OVERRIDES
FTP_PORT="${FTP_PORT:-21}"
PASV_MIN_PORT="${PASV_MIN_PORT:-50100}"
PASV_MAX_PORT="${PASV_MAX_PORT:-50200}"

# =========================================================
# LOGGING SETUP
# =========================================================
LOG_DIR="${FTP_ROOT}/logs"
MAIN_LOG="${FTP_ROOT}/logs/proftpd.log"
XFER_LOG="${FTP_ROOT}/logs/xfer.log"

mkdir -p "${FTP_ROOT}/logs"
chown -R "${FTP_UID}:${FTP_GID}" "${FTP_ROOT}/logs"
chmod 775 "${FTP_ROOT}/logs"
touch "${MAIN_LOG}"
touch "${XFER_LOG}"
chmod 664 "${MAIN_LOG}"
chmod 664 "${XFER_LOG}"

# Stream logs to stdout
tail -F "${MAIN_LOG}" "${XFER_LOG}" &
TAIL_PID=$!

cleanup_logs() {
  kill "${TAIL_PID}" 2>/dev/null || true
}

trap cleanup_logs TERM INT

# =========================================================
# LOG BANNER
# =========================================================
echo ""
echo "======================================================"
echo " PlcmSpIp-proFTPD Server"
echo "======================================================"
echo "User:        ${FTP_USER}"
echo "FTP Port:    ${FTP_PORT}"
echo "Passive:     ${PASV_MIN_PORT} - ${PASV_MAX_PORT}"
echo "PASV IP:     ${PASV_ADDRESS:-auto}"
echo "Root:        ${FTP_ROOT}"
echo "User Dir:    ${FTP_SHARED}"
echo "Main Log:    ${MAIN_LOG}"
echo "Xfer Log:    ${XFER_LOG}"
echo "======================================================"
echo ""
echo "https://github.com/tkrn/plcmspip-proftpd"
echo "https://hub.docker.com/r/tkrn/plcmspip-proftpd"
echo ""
echo "======================================================"
echo ""


# =========================================================
# VALIDATION (FAIL FAST, NO SILENT CORRUPTION)
# =========================================================
validate_int() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

if ! validate_int "$FTP_PORT"; then
  echo "[FATAL] FTP_PORT invalid"
  exit 1
fi

if ! validate_int "$PASV_MIN_PORT" || ! validate_int "$PASV_MAX_PORT"; then
  echo "[FATAL] Passive ports must be numeric"
  exit 1
fi

if [ "$PASV_MIN_PORT" -gt "$PASV_MAX_PORT" ]; then
  echo "[FATAL] PASV_MIN_PORT > PASV_MAX_PORT"
  exit 1
fi

# =========================================================
# USER / GROUP SETUP
# =========================================================
if getent group "${FTP_GID}" >/dev/null 2>&1; then
  FTP_GROUP="$(getent group "${FTP_GID}" | cut -d: -f1)"
else
  groupadd -g "${FTP_GID}" ftpgroup
  FTP_GROUP="ftpgroup"
fi

if ! id -u "${FTP_USER}" >/dev/null 2>&1; then
  useradd \
    -u "${FTP_UID}" \
    -g "${FTP_GROUP}" \
    -d "${FTP_SHARED}" \
    -s /usr/sbin/nologin \
    -M \
    "${FTP_USER}"
fi

echo "${FTP_USER}:${FTP_PASS}" | chpasswd

# =========================================================
# FILESYSTEM SAFETY
# =========================================================
mkdir -p "${FTP_ROOT}" "${FTP_SHARED}"

chown root:root "${FTP_ROOT}"
chmod 755 "${FTP_ROOT}"

chown -R "${FTP_USER}:${FTP_GROUP}" "${FTP_SHARED}"
chmod 775 "${FTP_SHARED}"

# ==========================
# PASV AUTO-DETECT (NEW)
# ==========================

detect_pasv_ip() {
  if [ -n "${PASV_ADDRESS:-}" ]; then
    echo "${PASV_ADDRESS}"
    return
  fi

  ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' && return
  hostname -i | awk '{print $1}' && return
  echo "127.0.0.1"
}

PASV_IP="$(detect_pasv_ip)"

echo "[INFO] Auto-detected PASV IP: ${PASV_IP}"

# =========================================================
# EXPORT FOR TEMPLATE
# =========================================================
export FTP_USER FTP_PASS FTP_UID FTP_GID FTP_GROUP \
       FTP_PORT FTP_ROOT FTP_SHARED PASV_IP \
       PASV_MIN_PORT PASV_MAX_PORT PASV_ADDRESS

# =========================================================
# RENDER CONFIG SAFELY
# =========================================================
CONF="/etc/proftpd/proftpd.conf"
TEMPLATE="/etc/proftpd/proftpd.conf.template"

if ! envsubst < "$TEMPLATE" > "$CONF"; then
  echo "[FATAL] Failed to render ProFTPD config"
  exit 1
fi

# =========================================================
# CONFIG SANITY CHECK (CRITICAL PROTECTION)
# =========================================================
if ! grep -q "PassivePorts" "$CONF"; then
  echo "[FATAL] PassivePorts missing after render"
  exit 1
fi

if grep -q "\${" "$CONF"; then
  echo "[FATAL] Unresolved variables detected in config"
  cat "$CONF"
  exit 1
fi

echo "[INFO] Config validated successfully"

# =========================================================
# START PROFTPD (FOREGROUND)
# =========================================================
echo "[INFO] Starting ProFTPD..."

exec proftpd -n -c "$CONF"