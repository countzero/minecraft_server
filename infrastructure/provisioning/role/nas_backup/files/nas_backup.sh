#!/usr/bin/env bash
#
# Copies the newest world backup of each day that is newer than the NAS
# repository's newest snapshot into it, then thins the repository out. Runs
# from nas_backup.service once the NAS answers; the repository is created by
# hand, so a foreign host or an empty share receives nothing.
#
set -euo pipefail

BACKUPS=/srv/minecraft_server/backups
# A fixed path keeps every snapshot in one group for the retention. It stays
# outside RESTIC_CACHE_DIR, which restic leaves out of every backup.
EXTRACTED=/var/cache/nas_backup/data
MOUNT_POINT=/run/nas_backup
HOST=$(hostname --short)
export RESTIC_REPOSITORY="${MOUNT_POINT}/${HOST}"

# The world is not secret, and a lost password would lose every backup; the
# data stays authenticated, so check still finds damage.
restic() {
    command restic --insecure-no-password "$@"
}

mkdir --parents "${MOUNT_POINT}"

# Without the page cache, writes skip the buffered path of two open kernel bugs,
# and check reads what lies on the NAS; nounix keeps chmod free of errors.
timeout 60 mount --types cifs "${NAS_BACKUP_SHARE}" "${MOUNT_POINT}" \
    --options "credentials=/etc/nas_backup/credentials,vers=3.1.1,cache=none,soft,nounix,echo_interval=10,file_mode=0600,dir_mode=0700"
trap 'timeout 30 umount "${MOUNT_POINT}" || umount --lazy "${MOUNT_POINT}"' EXIT

if ! restic cat config > /dev/null; then
    echo "No restic repository at ${NAS_BACKUP_SHARE}/${HOST}; create it by hand with restic init." >&2
    exit 1
fi

# Removes only the locks of a dead process on this machine or older than 30
# minutes, so a power cut never blocks the next run.
restic unlock

snapshot_times=$(restic snapshots --host "${HOST}" --json | jq --raw-output '.[].time')
newest_epoch=0
while read -r time; do
    [[ -n ${time} ]] || continue
    epoch=$(date --date="${time}" +%s)
    if (( epoch > newest_epoch )); then
        newest_epoch=${epoch}
    fi
done <<< "${snapshot_times}"

# Listing under mc-backup's lock never sees an archive it is still writing.
listing=$(flock --shared --wait 900 "${BACKUPS}/.mc-backup-lock" \
    find "${BACKUPS}" -maxdepth 1 -type f -name 'world-*.tar.gz' -printf '%f\n')
mapfile -t archives < <(sort <<< "${listing}")

# mc-backup names an archive by its UTC time; the snapshot takes the box's local
# time, so it lands in the day it was played.
declare -A newest_of_day=()
declare -A local_time_of=()
for name in "${archives[@]}"; do
    [[ ${name} =~ ^world-([0-9]{4})([0-9]{2})([0-9]{2})-([0-9]{2})([0-9]{2})([0-9]{2})\.tar\.gz$ ]] || continue
    utc="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]} ${BASH_REMATCH[4]}:${BASH_REMATCH[5]}:${BASH_REMATCH[6]} UTC"
    local_time=$(date --date="${utc}" '+%Y-%m-%d %H:%M:%S')
    local_time_of[${name}]=${local_time}
    newest_of_day[${local_time:0:10}]=${name}
done

added=false
for day in $(printf '%s\n' "${!newest_of_day[@]}" | sort); do
    name=${newest_of_day[${day}]}
    local_time=${local_time_of[${name}]}

    if (( $(date --date="${local_time}" +%s) <= newest_epoch )); then
        continue
    fi

    # restic matches unchanged files only file by file; fed the archive as one
    # stream, it stored the whole world again after a session that changed 2 of
    # 64 region files. A power cut while mc-backup wrote the archive leaves it
    # truncated, which the extraction finds.
    rm -rf "${EXTRACTED}"
    mkdir "${EXTRACTED}"
    if ! tar --extract --gzip --file "${BACKUPS}/${name}" --directory "${EXTRACTED}" 2> /dev/null; then
        echo "Skipping ${name}: the archive is incomplete." >&2
        continue
    fi

    restic backup --host "${HOST}" --tag minecraft_world --tag "src=${name}" --time "${local_time}" "${EXTRACTED}"
    added=true
done

if [[ ${added} == true ]]; then
    restic forget --host "${HOST}" \
        --keep-within-daily "${NAS_BACKUP_KEEP_WITHIN_DAILY}" \
        --keep-within-weekly "${NAS_BACKUP_KEEP_WITHIN_WEEKLY}" \
        --keep-within-monthly "${NAS_BACKUP_KEEP_WITHIN_MONTHLY}" \
        --prune
    restic check --read-data-subset=5%
fi
