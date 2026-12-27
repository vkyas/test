#!/data/data/com.termux/files/usr/bin/bash
# termux-setup-ssh.sh — pasang public key SSH untuk Termux
#
# Pemakaian (di Termux/HP):
#   bash termux-setup-ssh.sh          # pasang key + cek + pastikan sshd jalan
#   bash termux-setup-ssh.sh --debug  # jalankan sshd -d di foreground untuk lihat log

set -euo pipefail

PUBKEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMMgPdnnl5db11TekZ2xIqxEinwJ3SKbT8t1v802FeEz vky@archlinux'
KEY_BLOB='AAAAC3NzaC1lZDI1NTE5AAAAIMMgPdnnl5db11TekZ2xIqxEinwJ3SKbT8t1v802FeEz'
EXPECTED_FP='SHA256:DMSGC7jZLKpB/fp3OoTZuLQ/cojVWn9MmmBo9Omafiw'
CLIENT_TS_IP='100.104.209.58'

MODE='setup'
case "${1:-}" in
  '') ;;
  --debug) MODE='debug' ;;
  -h|--help)
    printf 'Pemakaian: bash %s [--debug]\n' "$0"
    exit 0
    ;;
  *)
    printf 'Opsi tidak dikenal: %s\n' "$1" >&2
    exit 2
    ;;
esac

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ "${HOME:-}" == *com.termux* ]] || die "jalankan di Termux (HP), bukan di Arch. HOME=${HOME:-?}"
command -v sshd >/dev/null 2>&1 || die "openssh belum terpasang. Jalankan: pkg install openssh"
[[ "$(id -u)" -ne 0 ]] || die "jangan dijalankan sebagai root."

USER_NAME="$(whoami)"
SSH_DIR="$HOME/.ssh"
AK="$SSH_DIR/authorized_keys"

printf '== Termux SSH setup ==\n'
printf 'user=%s\nhome=%s\n\n' "$USER_NAME" "$HOME"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
if [[ -e "$AK" ]]; then
  chmod 600 "$AK"
fi

if grep -qF "$KEY_BLOB" "$AK" 2>/dev/null; then
  printf 'Public key sudah ada di authorized_keys.\n'
else
  if [[ -s "$AK" && -n "$(tail -c 1 "$AK")" ]]; then
    printf '\n' >> "$AK"
  fi
  printf '%s\n' "$PUBKEY" >> "$AK"
  printf 'Public key ditambahkan ke authorized_keys.\n'
fi

chmod 600 "$AK"
chmod go-w "$HOME" "$SSH_DIR" 2>/dev/null || true

if [[ -L "$SSH_DIR" || -L "$AK" ]]; then
  printf 'PERINGATAN: .ssh/authorized_keys berupa symlink; StrictModes bisa menolak.\n'
fi

printf '\n== Permission ==\n'
ls -ld "$HOME" "$SSH_DIR" "$AK"
stat -c 'mode=%a owner=%U:%G file=%n' "$HOME" "$SSH_DIR" "$AK" 2>/dev/null || true

printf '\n== Fingerprint ==\n'
FP_OUT="$(ssh-keygen -lf "$AK" 2>&1 || true)"
printf '%s\n' "$FP_OUT"
grep -qF "$EXPECTED_FP" <<<"$FP_OUT" || die "fingerprint tidak cocok. Perbaiki isi $AK lalu jalankan ulang."

printf '\n== sshd -T ==\n'
SSHD_T="$(sshd -T 2>/dev/null || true)"
if [[ -z "$SSHD_T" ]]; then
  printf 'PERINGATAN: sshd -T gagal.\n'
  PORT=8022
else
  printf '%s\n' "$SSHD_T" | grep -Ei '^(port|pubkeyauthentication|authorizedkeysfile|strictmodes|authenticationmethods)' || true
  PORT="$(printf '%s\n' "$SSHD_T" | awk 'tolower($1)=="port" && !p {p=$2} END {if (p) print p}')"
  PORT="${PORT:-8022}"

  grep -qi '^pubkeyauthentication yes' <<<"$SSHD_T" || printf 'PERINGATAN: PubkeyAuthentication belum yes.\n'
  grep -qiE '^authorizedkeysfile .*\.ssh/authorized_keys' <<<"$SSHD_T" || printf 'PERINGATAN: AuthorizedKeysFile tidak menunjuk .ssh/authorized_keys.\n'
fi

if [[ "$MODE" == 'debug' ]]; then
  printf '\n== Mode debug sshd ==\n'
  printf 'Dari Arch jalankan:\n  ssh -vvv -o IdentitiesOnly=yes -i ~/.ssh/id_ed25519 -p %s %s@%s\n' "$PORT" "$USER_NAME" "$CLIENT_TS_IP"
  printf 'Tekan Ctrl+C untuk berhenti.\n\n'
  if command -v pkill >/dev/null 2>&1; then
    pkill -x sshd 2>/dev/null || true
  fi
  sleep 0.5
  exec sshd -d -p "$PORT"
fi

if command -v pgrep >/dev/null 2>&1 && pgrep -x sshd >/dev/null 2>&1; then
  printf '\nsshd sudah berjalan.\n'
else
  printf '\nMenjalankan sshd...\n'
  sshd || die "gagal menjalankan sshd"
  sleep 0.5
fi

if command -v pgrep >/dev/null 2>&1; then
  pgrep -x sshd >/dev/null 2>&1 || printf 'PERINGATAN: proses sshd tidak terdeteksi.\n'
fi

printf '\n== Selesai ==\n'
printf 'Tes dari Arch:\n  ssh -o IdentitiesOnly=yes -i ~/.ssh/id_ed25519 -p %s %s@%s\n' "$PORT" "$USER_NAME" "$CLIENT_TS_IP"
