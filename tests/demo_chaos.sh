#!/usr/bin/env bash
set -euo pipefail

SERVICE_NAME="${1:-app.service}"
HEALTH_URL="${2:-http://127.0.0.1:8080/health}"
TARGET_HOST="${3:-127.0.0.1}"
REPORT_DIR="${4:-/tmp/uk5_chaos_demo}"

mkdir -p "$REPORT_DIR"
TS="$(date +%Y%m%d_%H%M%S)"
REPORT_FILE="${REPORT_DIR}/chaos_report_${TS}.txt"
TRAFFIC_PID=""

cleanup() {
  if [[ -n "$TRAFFIC_PID" ]] && kill -0 "$TRAFFIC_PID" 2>/dev/null; then
    kill "$TRAFFIC_PID" 2>/dev/null || true
    wait "$TRAFFIC_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

now_ms() {
  date +%s%3N
}

{
  echo "=========================================="
  echo "CHAOS & RESILIENCE DEMO REPORT ($TS)"
  echo "Service : $SERVICE_NAME"
  echo "Health  : $HEALTH_URL"
  echo "=========================================="

  echo ""
  echo "[1/6] Cek status awal layanan & endpoint /health..."
  systemctl status "$SERVICE_NAME" --no-pager || true
  curl -fsS -m 3 "$HEALTH_URL" && echo "" || echo "[WARN] Health check awal belum 200 OK"

  echo ""
  echo "[2/6] Menyalakan background request loop..."
  (
    while true; do
      curl -s -m 1 "$HEALTH_URL" >/dev/null || true
      sleep 0.05
    done
  ) &
  TRAFFIC_PID=$!
  sleep 0.5

  echo ""
  echo "[3/6] Mengirim SIGKILL (kill -9) ke MainPID layanan saat request mengalir..."
  MAIN_PID="$(systemctl show -p MainPID --value "$SERVICE_NAME" || true)"
  if [[ -z "$MAIN_PID" || "$MAIN_PID" -eq 0 ]]; then
    echo "[ERROR] MainPID untuk $SERVICE_NAME tidak ditemukan." >&2
    exit 1
  fi

  START_MS="$(now_ms)"
  kill -9 "$MAIN_PID"
  echo "PID $MAIN_PID dihentikan paksa dengan kill -9."

  RECOVERED=0
  ELAPSED_MS=0
  while true; do
    NOW="$(now_ms)"
    ELAPSED_MS=$((NOW - START_MS))
    if curl -fsS -m 1 "$HEALTH_URL" >/dev/null 2>&1; then
      if systemctl is-active --quiet "$SERVICE_NAME"; then
        RECOVERED=1
        break
      fi
    fi
    if [[ "$ELAPSED_MS" -ge 10000 ]]; then
      break
    fi
    sleep 0.05
  done

  RECOVERY_SEC="$(awk "BEGIN { printf \"%.3f\", ${ELAPSED_MS}/1000 }")"
  echo "Waktu pemulihan terukur: ${RECOVERY_SEC} detik (${ELAPSED_MS} ms)"
  if [[ "$RECOVERED" -eq 1 && "$ELAPSED_MS" -lt 2000 ]]; then
    echo "[PASS] Pemulihan berhasil di bawah 2 detik."
  elif [[ "$RECOVERED" -eq 1 ]]; then
    echo "[WARN] Pulih, tetapi >= 2 detik (${RECOVERY_SEC}s). Periksa RestartSec pada unit systemd."
  else
    echo "[FAIL] Layanan belum pulih dalam 10 detik."
  fi

  cleanup
  TRAFFIC_PID=""

  echo ""
  echo "[4/6] systemctl status & journalctl terbaru..."
  systemctl status "$SERVICE_NAME" --no-pager || true
  journalctl -u "$SERVICE_NAME" -n 25 --no-pager || true

  echo ""
  echo "[5/6] systemd-analyze security untuk $SERVICE_NAME..."
  if command -v systemd-analyze >/dev/null 2>&1; then
    systemd-analyze security "$SERVICE_NAME" --no-pager || true
  else
    echo "[INFO] systemd-analyze tidak tersedia."
  fi

  echo ""
  echo "[6/6] Nmap self-scan pada $TARGET_HOST..."
  if command -v nmap >/dev/null 2>&1; then
    nmap -sV -T4 "$TARGET_HOST" || true
  else
    echo "[INFO] nmap tidak tersedia."
  fi
} | tee "$REPORT_FILE"

echo "[OK] Laporan chaos demo tersimpan di: $REPORT_FILE"
