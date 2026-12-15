#!/usr/bin/env bash
#
# Runs in build_stick.ps1's container, in /work: appends the answer files and
# the public key to both installer initrds of the netinst image named in $1,
# because the menu's default *Graphical install* boots the gtk one, and writes
# /work/out.iso. The Wi-Fi and the password come from the environment.
#
set -euo pipefail

iso="$1"

apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -qq --yes --no-install-recommends cpio openssl xorriso > /dev/null

hash="$(printf '%s' "${BOX_ANSIBLE_PASSWORD}" | openssl passwd -6 -stdin)"
cat > secrets.cfg <<EOF
d-i netcfg/wireless_essid string ${BOX_WIFI_SSID}
d-i netcfg/wireless_essid_again string ${BOX_WIFI_SSID}
d-i netcfg/wireless_wpa string ${BOX_WIFI_PASSPHRASE}
d-i passwd/user-password-crypted password ${hash}
EOF

xorriso -osirrox on -indev "${iso}" \
    -extract /install.amd/initrd.gz initrd.gz \
    -extract /install.amd/gtk/initrd.gz gtk_initrd.gz \
    -extract /md5sum.txt md5sum.txt
chmod u+w initrd.gz gtk_initrd.gz md5sum.txt

for initrd in initrd gtk_initrd; do
    gunzip "${initrd}.gz"
    printf '%s\n' preseed.cfg shared.cfg secrets.cfg authorized_keys |
        cpio --quiet --create --format=newc --append --file="${initrd}"
    gzip -9 "${initrd}"
done

for entry in 'initrd.gz install.amd/initrd.gz' 'gtk_initrd.gz install.amd/gtk/initrd.gz'; do
    read -r file path <<< "${entry}"
    sum="$(md5sum < "${file}" | cut --characters=1-32)"
    sed --in-place "s|^[0-9a-f]\{32\}  \./${path}\$|${sum}  ./${path}|" md5sum.txt
    grep --quiet --fixed-strings "${sum}  ./${path}" md5sum.txt
done

# replay keeps the image's El Torito and System Area boot setup, so the result
# still boots by BIOS and UEFI from a stick written byte for byte.
rm --force out.iso
xorriso -indev "${iso}" -outdev out.iso \
    -overwrite nondir \
    -map initrd.gz /install.amd/initrd.gz \
    -map gtk_initrd.gz /install.amd/gtk/initrd.gz \
    -map md5sum.txt /md5sum.txt \
    -boot_image any replay
