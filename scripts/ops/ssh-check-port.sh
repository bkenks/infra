#!/usr/bin/env bash
# Prints "true" if an SSH server answers on host:port, otherwise "false".
# Usage: ssh-check-port.sh <host> <port>

host="$1"
port="$2"
timeout_seconds=3

ssh_port_is_usable() {
  ssh-keyscan -T "${timeout_seconds}" -p "${port}" "${host}" 2>/dev/null | grep -q .
}

if ssh_port_is_usable; then
  echo true
else
  echo false
fi