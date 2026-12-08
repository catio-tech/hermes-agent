#!/usr/bin/env bash
# Fork-aware update for hosts seated on catio-custom (run as the hermes user).
# NEVER use stock `hermes update` on these hosts: its flow assumes upstream
# checkouts and can move the checkout off catio-custom, dropping the custom
# layer. This script: fetch upstream -> merge onto catio-custom -> rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
git remote get-url upstream >/dev/null 2>&1 || git remote add upstream https://github.com/NousResearch/hermes-agent.git
git fetch origin catio-custom
git fetch upstream main
git checkout catio-custom
git merge --no-edit upstream/main
echo "== verification sweep"
FAIL=0
for f in $(git diff --name-only HEAD@{1}..HEAD -- '*.py' 2>/dev/null); do
  python3 -m py_compile "$f" || FAIL=1
done
[ "$FAIL" = 0 ] || { echo "py_compile FAILED — resolve before pushing/continuing"; exit 1; }
echo "== rebuilding env"
bash scripts/install.sh
echo "== scheduling detached gateway reload (tree changed; running gateway holds stale modules)"
# A tree change under a running gateway makes the next plugin reconcile fail with ImportError
# and drops Slack for every profile (2026-12-08 outage). The helper sleeps 20s so the caller's
# report lands first. Backstop: gateway-health-watchdog.timer reloads on code_sha drift.
if [ -x "$HOME/.hermes/scripts/hermes-fork-update-restart.sh" ]; then
  systemd-run --user --collect --unit="hermes-fork-update-reload-$(date +%s)" \
    "$HOME/.hermes/scripts/hermes-fork-update-restart.sh" || \
    echo "WARN: could not schedule reload; gateway-health-watchdog will reload within ~15 min"
else
  echo "WARN: restart helper missing; reload the gateway manually"
fi
echo "== done."
