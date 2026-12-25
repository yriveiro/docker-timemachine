#!/usr/bin/env bash

set -euo pipefail

container=timemachine-ci

cleanup() {
  docker rm --force "${container}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

docker run --rm --entrypoint /bin/sh timemachine:ci -c 'smbd --version && nmbd --version && command -v s6-svscan >/dev/null && sh -n /entrypoint.sh && sh -n /healthcheck.sh'

docker run --detach --name "${container}" timemachine:ci >/dev/null

wait_for_health() {
  for _ in $(seq 1 30); do
    if docker exec "${container}" /healthcheck.sh >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  docker logs "${container}"
  return 1
}

wait_for_health
docker restart "${container}" >/dev/null
wait_for_health
