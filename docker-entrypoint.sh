#!/bin/sh
set -e

mkdir -p /root/.ssh
chmod 700 /root/.ssh

if [ -f /keys/vpn_ed25519 ]; then
  install -m 600 /keys/vpn_ed25519 /root/.ssh/vpn_ed25519
fi
if [ -f /keys/vpn_ed25519.pub ]; then
  install -m 644 /keys/vpn_ed25519.pub /root/.ssh/vpn_ed25519.pub
fi

need_ask_pass=0
has_ask_pass_flag=0

for arg in "$@"; do
  case "$arg" in
    -k|--ask-pass)
      has_ask_pass_flag=1
      ;;
  esac
done

if [ "$has_ask_pass_flag" -eq 0 ]; then
  case "${ANSIBLE_ASK_PASS:-auto}" in
    1|true|yes|on)
      need_ask_pass=1
      ;;
    auto)
      if [ -f /work/inventories/vpn/hosts.ini ] && grep -Eq 'ansible_user[[:space:]]*=[[:space:]]*root' /work/inventories/vpn/hosts.ini; then
        need_ask_pass=1
      fi
      ;;
  esac
fi

if [ "$need_ask_pass" -eq 1 ]; then
  set -- --ask-pass "$@"
  case "${ANSIBLE_SSH_ARGS:-}" in
    *PubkeyAuthentication=*)
      ;;
    *)
      if [ -n "${ANSIBLE_SSH_ARGS:-}" ]; then
        export ANSIBLE_SSH_ARGS="$ANSIBLE_SSH_ARGS -o PreferredAuthentications=password -o PubkeyAuthentication=no"
      else
        export ANSIBLE_SSH_ARGS="-F /dev/null -o PreferredAuthentications=password -o PubkeyAuthentication=no"
      fi
      ;;
  esac
fi

exec ansible-playbook "$@"
