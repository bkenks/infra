#!/usr/bin/env bash

injectSecrets() {
  OP_CREDS_ENV="/mnt/credentials/onepassword.env"

  set -a
  . "$OP_CREDS_ENV"
  set +a
  
  exec fnox exec -- "$@"
}
