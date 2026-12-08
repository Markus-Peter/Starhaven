#!/usr/bin/env bash
# Only signed Starhaven images are accepted as updates.
# CI signs every pushed image with cosign (key: GitHub secret SIGNING_SECRET);
# the public key is system_files/etc/pki/containers/starhaven.pub. bootc pulls
# through containers/image, which applies /etc/containers/policy.json.
set -xeuo pipefail

pub=/etc/pki/containers/starhaven.pub
policy=/etc/containers/policy.json
repo=ghcr.io/markus-peter/starhaven   # registry paths are lowercase

grep -q 'BEGIN PUBLIC KEY' "${pub}"
test -f /etc/containers/registries.d/starhaven.yaml
test -f "${policy}"   # from containers-common

jq --arg repo "${repo}" --arg key "${pub}" \
   '.transports.docker[$repo] = [{"type": "sigstoreSigned", "keyPath": $key, "signedIdentity": {"type": "matchRepository"}}]' \
   "${policy}" > /tmp/policy.json
install -m 0644 /tmp/policy.json "${policy}"
cat "${policy}"
test "$(jq -r --arg repo "${repo}" '.transports.docker[$repo][0].type' "${policy}")" = sigstoreSigned
