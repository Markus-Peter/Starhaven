#!/usr/bin/env bash
# Move a build to a release channel by retagging it. Nothing is rebuilt and
# nothing is signed again: the signature belongs to the image's digest, and a
# channel is only another name (tag) for that digest.
#
#   promote.sh <variant> <from> <to> [--dry-run]
#
#   variant  mini | dx | tuxedo-dx
#   from     a channel (dev, testing), a build date (20261211, 20261211.1),
#            a digest (sha256:...) or any full tag of the image
#   to       dev | testing | stable
#
# Rules:
#   - the build must be signed with Starhaven's key and be of this variant;
#   - stable only takes a build that is, or once was, in testing;
#   - testing and stable also get a permanent tag (<variant>-testing-<date>),
#     which is how "once was in testing" is known later;
#   - with stable the old plain tags follow (<variant>, and latest for dx), so
#     systems installed before the channels existed keep getting updates.
#
# Needs skopeo, cosign, jq; for a real run a login to the registry with write access.
# Environment: IMAGE (default ghcr.io/markus-peter/starhaven), PUBKEY,
# ALLOW_UNLABELLED=1 (builds from before 2026-12-11 carry no variant label).
set -euo pipefail

IMAGE=${IMAGE:-ghcr.io/markus-peter/starhaven}
here=$(cd "$(dirname "$0")/.." && pwd)
PUBKEY=${PUBKEY:-${here}/system_files/etc/pki/containers/starhaven.pub}

variant=${1:?variant}; from=${2:?from}; to=${3:?to}
dry=no
[[ ${4:-} == --dry-run ]] && dry=yes
say() { printf '%s\n' "$*"; }
fail() { say "PROMOTE: refused: $*" >&2; exit 1; }

case ${variant} in
    mini) edition=mini; hardware=all ;;
    dx) edition=dx; hardware=all ;;
    tuxedo-dx) edition=dx; hardware=tuxedo ;;
    *) fail "unknown variant '${variant}' (mini, dx, tuxedo-dx)" ;;
esac
case ${to} in dev|testing|stable) ;; *) fail "unknown channel '${to}' (dev, testing, stable)" ;; esac

digest_of() { skopeo inspect --no-tags --format '{{.Digest}}' "docker://${IMAGE}:$1" 2> /dev/null || true; }

# --- which build -------------------------------------------------------------------
if [[ ${from} == sha256:* ]]; then
    digest=${from}
    source_name=${from}
else
    case ${from} in
        dev|testing|stable) tag=${variant}-${from} ;;
        [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]|[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].[0-9]*) tag=${variant}-${from} ;;
        *) tag=${from} ;;
    esac
    digest=$(digest_of "${tag}")
    [[ -n ${digest} ]] || fail "there is no image ${IMAGE}:${tag}"
    source_name=${tag}
fi
say "build: ${source_name} = ${digest}"

# --- signed by us --------------------------------------------------------------------
cosign verify --key "${PUBKEY}" "${IMAGE}@${digest}" > /dev/null 2>&1 \
    || fail "${digest} is not signed with Starhaven's key"
say "signature: ok"

# --- the right variant ---------------------------------------------------------------
labels=$(skopeo inspect --no-tags "docker://${IMAGE}@${digest}" | jq -c '.Labels // {}')
label() { jq -r --arg key "$1" '.[$key] // empty' <<< "${labels}"; }
version=$(label org.opencontainers.image.version)
got_edition=$(label io.github.markus-peter.starhaven.edition)
got_hardware=$(label io.github.markus-peter.starhaven.hardware)
if [[ -z ${got_edition} && ${ALLOW_UNLABELLED:-} == 1 ]]; then
    say "variant: not recorded in this build (older than the labels); allowed by ALLOW_UNLABELLED"
elif [[ ${got_edition} != "${edition}" || ${got_hardware} != "${hardware}" ]]; then
    fail "this build is edition '${got_edition:-?}', hardware '${got_hardware:-?}', not ${variant}"
else
    say "variant: ${variant}, version ${version}"
fi
# 2026.12.11.1 -> 20261211.1 ; a build without a version gets the start of its digest
if [[ ${version} =~ ^([0-9]{4})\.([0-9]{2})\.([0-9]{2})(\.[0-9]+)?$ ]]; then
    date_tag=${BASH_REMATCH[1]}${BASH_REMATCH[2]}${BASH_REMATCH[3]}${BASH_REMATCH[4]}
else
    date_tag=${digest#sha256:}
    date_tag=${date_tag:0:12}
fi

# --- stable only from testing ----------------------------------------------------------
if [[ ${to} == stable ]]; then
    was_testing=no
    [[ $(digest_of "${variant}-testing") == "${digest}" ]] && was_testing=yes
    if [[ ${was_testing} == no ]]; then
        while read -r tag; do
            if [[ $(digest_of "${tag}") == "${digest}" ]]; then was_testing=yes; break; fi
        done < <(skopeo list-tags "docker://${IMAGE}" | jq -r '.Tags[]' | grep -E "^${variant}-testing-" || true)
    fi
    [[ ${was_testing} == yes ]] || fail "this build was never in testing; promote it to testing first"
    say "was in testing: yes"
fi

# --- the tags it gets ---------------------------------------------------------------------
tags=("${variant}-${to}")
[[ ${to} != dev ]] && tags+=("${variant}-${to}-${date_tag}")
if [[ ${to} == stable ]]; then
    tags+=("${variant}")
    [[ ${variant} == dx ]] && tags+=("latest")
fi

for tag in "${tags[@]}"; do
    before=$(digest_of "${tag}")
    if [[ ${before} == "${digest}" ]]; then
        say "tag ${tag}: already this build"
        continue
    fi
    if [[ ${dry} == yes ]]; then
        say "tag ${tag}: would move (now: ${before:-none})"
        continue
    fi
    skopeo copy --all --preserve-digests "docker://${IMAGE}@${digest}" "docker://${IMAGE}:${tag}" > /dev/null
    [[ $(digest_of "${tag}") == "${digest}" ]] || fail "tag ${tag} does not point at the build after copying"
    cosign verify --key "${PUBKEY}" "${IMAGE}:${tag}" > /dev/null 2>&1 \
        || fail "tag ${tag} does not verify after copying"
    say "tag ${tag}: moved (was: ${before:-none}), signature verified"
done

if [[ -n ${GITHUB_OUTPUT:-} ]]; then
    { echo "digest=${digest}"; echo "version=${version}"; } >> "${GITHUB_OUTPUT}"
fi
if [[ ${dry} == yes ]]; then say "PROMOTE: dry run, nothing changed"; else say "PROMOTE: ${variant} ${version:-${date_tag}} is now ${to}"; fi
